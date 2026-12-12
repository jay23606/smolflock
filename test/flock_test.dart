import 'dart:async';
import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';

/// An engine whose behavior a test decides.
class FakeEngine implements Engine {
  FakeEngine(this.behavior);

  final Future<String> Function(Job job, CancelToken cancel) behavior;
  int started = 0;
  int cancelled = 0;
  int running = 0;
  int mostAtOnce = 0;

  @override
  String get name => 'fake';

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    started++;
    running++;
    if (running > mostAtOnce) mostAtOnce = running;
    unawaited(cancel.whenCancelled.then((_) => cancelled++));
    try {
      return Answer(await behavior(job, cancel));
    } finally {
      running--;
    }
  }
}

FakeEngine _good([int ms = 5]) => FakeEngine((job, _) async {
  await Future<void>.delayed(Duration(milliseconds: ms));
  return 'ok ${job.prompt}';
});

/// Works until it is cancelled.
FakeEngine _stuck() => FakeEngine((_, cancel) async {
  await cancel.whenCancelled;
  return '';
});

List<Job> _jobs(int n, {bool Function(String)? accept}) => [
  for (var i = 0; i < n; i++)
    Job(
      id: 'job-$i',
      prompt: 'p$i',
      check: (a) => [if (!(accept?.call(a) ?? a.startsWith('ok'))) 'bad'],
    ),
];

void main() {
  late FlockKey key;
  final servers = <WorkerServer>[];
  final flocks = <Flock>[];

  setUp(() async => key = await FlockKey.generate());
  tearDown(() async {
    for (final flock in flocks) {
      await flock.close();
    }
    for (final server in servers) {
      await server.stop();
    }
    flocks.clear();
    servers.clear();
  });

  Future<WorkerServer> serve(
    Engine engine, {
    String name = 'w',
    int slots = 1,
    FlockKey? as,
    bool Function()? canWork,
  }) async {
    final server = WorkerServer(
      key: as ?? key,
      engine: engine,
      name: name,
      slots: slots,
      announce: false,
      canWork: canWork,
    );
    servers.add(server);
    await server.start();
    return server;
  }

  Future<Flock> connect({int? expecting, Worker? local}) async {
    final flock = Flock(
      key: key,
      discover: false,
      local: local,
      peers: [for (final s in servers) (host: '127.0.0.1', port: s.boundPort)],
    );
    flocks.add(flock);
    await flock.open();
    await flock.waitForWorkers(
      expecting ?? servers.length + (local == null ? 0 : 1),
      const Duration(seconds: 3),
    );
    return flock;
  }

  Future<RunReport> run(
    Flock flock,
    List<Job> jobs, {
    SchedulerOptions options = const SchedulerOptions(
      lease: Duration(milliseconds: 600),
      noWorkersTimeout: Duration(seconds: 2),
    ),
    void Function(RunEvent)? onEvent,
  }) => Scheduler(
    workers: () => flock.workers,
    changes: flock.changes,
    options: options,
  ).run(jobs, onEvent: onEvent).timeout(const Duration(seconds: 20));

  test('every job gets its own answer, in order', () async {
    await serve(_good(), name: 'a');
    await serve(_good(), name: 'b', slots: 3);
    final report = await run(await connect(), _jobs(50));
    expect([
      for (final r in report.results) r.answer!.text,
    ], List.generate(50, (i) => 'ok p$i'));
    expect(report.count(Outcome.passed), 50);
    expect(report.workers, hasLength(2));
  });

  test('other devices do not see the names of files', () async {
    final seen = <String>[];
    await serve(
      FakeEngine((job, _) async {
        seen.add(job.id);
        return 'ok';
      }),
    );
    await run(await connect(), [
      Job(id: '/Users/me/divorce.txt:1', prompt: 'p'),
    ]);
    expect(seen, hasLength(1));
    expect(seen.single, isNot(contains('divorce')));
  });

  test('a fast device does more of the work', () async {
    await serve(_good(5), name: 'fast');
    await serve(_good(60), name: 'slow');
    final report = await run(await connect(), _jobs(40));
    final done = {for (final w in report.workers.values) w.name: w.answers};
    expect(done['fast'], greaterThan(done['slow']! * 3));
  });

  test('a device never runs more jobs than it offered', () async {
    final engine = _good(20);
    await serve(engine, slots: 2);
    await run(await connect(), _jobs(12));
    expect(engine.mostAtOnce, 2);
  });

  test('a device that is unplugged loses nothing', () async {
    final doomed = await serve(_good(20), name: 'doomed', slots: 4);
    await serve(_good(20), name: 'safe');
    final report = await run(
      await connect(),
      _jobs(30),
      onEvent: (e) {
        if (e.finished == 8) unawaited(doomed.stop());
      },
    );
    expect(report.count(Outcome.passed), 30);
    expect(report.retries, greaterThan(0));
  });

  test('a device that goes silent without leaving is replaced', () async {
    // Looks like a phone that walked out of Wi-Fi range: the connection stays
    // open but nothing arrives any more.
    final silent = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(silent.close);
    final real = await serve(_stuck(), name: 'silent');
    silent.listen((a) async {
      final b = await Socket.connect('127.0.0.1', real.boundPort);
      var forwarded = 0;
      a.listen(b.add, onDone: b.destroy, onError: (_) {});
      // Pass on the handshake and the welcome, then nothing.
      b.listen(
        (d) {
          if (forwarded++ < 2) a.add(d);
        },
        onDone: a.destroy,
        onError: (_) {},
      );
    });
    await serve(_good(), name: 'good');
    final flock = Flock(
      key: key,
      discover: false,
      peers: [
        (host: '127.0.0.1', port: silent.port),
        (host: '127.0.0.1', port: servers.last.boundPort),
      ],
    );
    flocks.add(flock);
    await flock.open();
    await flock.waitForWorkers(2, const Duration(seconds: 3));
    expect(flock.workers, hasLength(2));
    final report = await run(
      flock,
      _jobs(5),
      options: const SchedulerOptions(
        lease: Duration(milliseconds: 400),
        backups: false,
      ),
    );
    expect(report.count(Outcome.passed), 5);
    expect(report.workers.values.firstWhere((w) => w.name == 'silent').lost, 1);
  });

  test('a device that joins late helps at once', () async {
    await serve(_good(30), name: 'early');
    final flock = Flock(
      key: key,
      discover: false,
      peers: [(host: '127.0.0.1', port: servers.single.boundPort)],
    );
    flocks.add(flock);
    await flock.open();
    await flock.waitForWorkers(1, const Duration(seconds: 3));
    await servers.single.stop();
    final running = run(flock, _jobs(5));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final again = WorkerServer(
      key: key,
      engine: _good(),
      name: 'late',
      port: flock.peers.single.port,
      announce: false,
    );
    servers.add(again);
    await again.start();
    final report = await Scheduler(
      workers: () => flock.workers,
      changes: flock.changes,
    ).run(_jobs(1));
    expect(report.results.single.worker, 'late');
    await running;
  });

  test('a bad answer is retried on another device', () async {
    final bad = FakeEngine((_, _) async => 'nonsense');
    await serve(bad, name: 'bad');
    await serve(_good(), name: 'good');
    final report = await run(await connect(), _jobs(6));
    expect(report.count(Outcome.passed), 6);
    expect({for (final r in report.results) r.worker}, {'good'});
  });

  test('an answer that never passes is flagged, not hidden', () async {
    await serve(FakeEngine((_, _) async => 'nonsense'));
    final report = await run(await connect(), _jobs(1));
    final result = report.results.single;
    expect(result.outcome, Outcome.flagged);
    expect(result.answer!.text, 'nonsense');
    expect(result.problems, ['bad']);
    expect(result.tries, 4);
  });

  test('an engine that crashes is reported as failed', () async {
    await serve(FakeEngine((_, _) async => throw StateError('no memory')));
    final report = await run(await connect(), _jobs(1));
    expect(report.results.single.outcome, Outcome.failed);
    expect(report.results.single.problems.single, contains('no memory'));
  });

  test('an idle device races a slow one, and the loser is stopped', () async {
    final slow = _stuck();
    await serve(slow, name: 'slow');
    await serve(_good(20), name: 'fast');
    final report = await run(await connect(), _jobs(4));
    expect(report.count(Outcome.passed), 4);
    expect(report.backups, 1);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(slow.cancelled, 1);
  });

  test('a device that says no is asked again later', () async {
    var allowed = false;
    await serve(_good(), canWork: () => allowed);
    Timer(const Duration(milliseconds: 700), () => allowed = true);
    final report = await run(await connect(), _jobs(2));
    expect(report.count(Outcome.passed), 2);
    expect(report.results.first.tries, 1);
  });

  test('gives up when every device keeps saying no', () async {
    await serve(_good(), canWork: () => false);
    final report = await run(await connect(), _jobs(2));
    expect(report.count(Outcome.failed), 2);
    expect(report.results.first.problems, ['every device was busy']);
  });

  test('gives up when there is no device', () async {
    final report = await run(await connect(), _jobs(2));
    expect(report.results.first.problems, ['no device was available']);
  });

  test('a run can be cancelled', () async {
    final engine = _stuck();
    await serve(engine);
    final flock = await connect();
    final cancel = CancelToken();
    Timer(const Duration(milliseconds: 200), cancel.cancel);
    final report = await Scheduler(
      workers: () => flock.workers,
    ).run(_jobs(3), cancel: cancel);
    expect(report.count(Outcome.failed), 3);
    expect(report.results.first.problems, ['cancelled']);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(engine.cancelled, 1);
  });

  group('runSkill', () {
    final skill = Skill.parse('''
name: test
description: A test.
prompt: "piece {{input}}"
split: lines
finish: "merge {{input}}"
''');
    Future<SkillReport> runOn(Engine engine, Map<String, String> inputs) async {
      final worker = LocalWorker(engine);
      return runSkill(
        skill: skill,
        inputs: inputs,
        scheduler: Scheduler(workers: () => [worker]),
      );
    }

    test('merges the pieces of each input, in order', () async {
      final report = await runOn(
        FakeEngine((job, _) async => '<${job.prompt}>'),
        {'a': 'one\ntwo', 'b': 'three'},
      );
      expect(
        {for (final d in report.documents) d.source: d.text},
        {'a': '<merge <piece one>\n<piece two>>', 'b': '<piece three>'},
      );
      expect(report.runs, hasLength(2));
    });

    test('does not hide a missing piece behind a merged text', () async {
      final report = await runOn(
        FakeEngine(
          (job, _) async =>
              job.prompt.contains('two') ? throw StateError('broken') : 'fine',
        ),
        {'a': 'one\ntwo'},
      );
      expect(report.documents.single.outcome, Outcome.failed);
      expect(report.documents.single.text, 'fine\n');
      expect(report.documents.single.problems.keys, ['a:2']);
    });
  });

  test('works alone with a local model', () async {
    final flock = await connect(local: LocalWorker(_good()));
    expect((await run(flock, _jobs(3))).count(Outcome.passed), 3);
  });

  test('an empty list of jobs is finished at once', () async {
    expect((await run(await connect(), [])).results, isEmpty);
  });

  test('a job too large to send fails with a reason', () async {
    await serve(_good());
    final report = await run(await connect(), [
      Job(id: 'huge', prompt: 'x' * (5 * 1024 * 1024)),
    ]);
    expect(report.results.single.outcome, Outcome.failed);
    expect(report.results.single.problems.single, contains('limit'));
  });

  test('a device from another flock is refused', () async {
    final engine = _good();
    await serve(engine, as: await FlockKey.generate());
    final flock = await connect(expecting: 1);
    expect(flock.workers, isEmpty);
    expect(flock.refused, hasLength(1));
    expect(engine.started, 0);
  });

  test('strangers who connect and say nothing are dropped', () async {
    await serve(_good());
    final socket = await Socket.connect('127.0.0.1', servers.single.boundPort);
    await socket.drain<void>().timeout(const Duration(seconds: 8));
    socket.destroy();
  });
}
