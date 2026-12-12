import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:smolflock/smolflock.dart';

import 'lender.dart';

/// The skills that come with the app, in the order they are shown.
Future<List<Skill>> loadSkills() async => [
  for (final name in ['summarize', 'translate', 'classify', 'extract'])
    Skill.parse(
      await rootBundle.loadString('packages/smolflock/skills/$name/skill.yaml'),
    ),
];

/// Gives the flock work and follows how it goes.
class FlockWork extends ChangeNotifier {
  FlockWork({
    required this.flockKey,
    required this.lender,
    this.discover = true,
  });

  final FlockKey flockKey;
  final Lender lender;
  final bool discover;

  Flock? _flock;
  CancelToken? _cancel;
  int? _ownPort;

  /// Finished and all jobs of the current run, or null if there is none.
  ({int finished, int total})? progress;

  /// What happened last, for the user.
  String? message;
  SkillReport? report;
  String? problem;

  bool get isRunning => _cancel != null;

  List<Worker> get devices => _flock?.workers ?? const [];

  /// Starts to look for devices.
  Future<void> open() async {
    if (_flock != null) return;
    final flock = _flock = Flock(key: flockKey, discover: discover);
    flock.changes.listen((_) => notifyListeners());
    lender.addListener(_useOwnDevice);
    await lender.phone.hearOthers(on: true);
    try {
      await flock.open();
    } on SocketException catch (e) {
      problem = 'Cannot look for devices on this network: ${e.message}';
      notifyListeners();
    }
    _useOwnDevice();
  }

  Future<void> close() async {
    cancel();
    lender.removeListener(_useOwnDevice);
    final flock = _flock;
    _flock = null;
    await lender.phone.hearOthers(on: false);
    await flock?.close();
  }

  /// This device is in the flock like any other once it is lent.
  void _useOwnDevice() {
    final port = lender.port;
    if (port != null && port != _ownPort) {
      unawaited(_flock?.connectTo('127.0.0.1', port));
    }
    _ownPort = port;
  }

  Future<void> run(
    Skill skill,
    Map<String, String> inputs,
    Map<String, String> params,
  ) async {
    final flock = _flock;
    if (flock == null || isRunning) return;
    final cancel = _cancel = CancelToken();
    report = null;
    problem = null;
    message = null;
    progress = (finished: 0, total: 1);
    notifyListeners();
    try {
      final result = await runSkill(
        skill: skill,
        inputs: inputs,
        params: params,
        scheduler: Scheduler(
          workers: () => flock.workers,
          changes: flock.changes,
        ),
        cancel: cancel,
        onEvent: (event) {
          progress = (finished: event.finished, total: event.total);
          message = event.message;
          notifyListeners();
        },
      );
      if (!cancel.isCancelled) report = result;
    } on FormatException catch (e) {
      problem = e.message;
    } finally {
      _cancel = null;
      progress = null;
      if (_flock != null) notifyListeners();
    }
  }

  void cancel() => _cancel?.cancel();
}
