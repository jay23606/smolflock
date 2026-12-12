import 'dart:async';

import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/phone.dart';
import 'package:smolflock_app/phone_engine.dart';

class FakePhone implements Phone {
  final _status = StreamController<PhoneStatus?>.broadcast();
  bool awake = false;
  String? notification;

  void set({bool charging = true, double celsius = 30}) => _status.add(
    PhoneStatus(battery: 80, charging: charging, celsius: celsius),
  );
  void tapStop() => _status.add(null);

  @override
  String get noun => 'phone';
  @override
  bool get isHandheld => true;
  @override
  Stream<PhoneStatus?> get status => _status.stream;
  @override
  Future<String> name() async => 'Test phone';
  @override
  Future<void> askToNotify() async {}
  @override
  Future<void> keepAwake(String notification) async {
    awake = true;
    this.notification = notification;
  }

  @override
  Future<void> letSleep() async => awake = false;
  @override
  Future<void> hearOthers({required bool on}) async {}
}

class FakeEngine implements DisposableEngine {
  bool disposed = false;

  @override
  String get name => 'fake';

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async => const Answer('ok');

  @override
  Future<void> dispose() async => disposed = true;
}
