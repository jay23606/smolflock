import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/chat.dart';
import 'package:smolflock_app/chat_screen.dart';
import 'package:smolflock_app/lender.dart';
import 'package:smolflock_app/local_model.dart';
import 'package:smolflock_app/main.dart';
import 'package:smolflock_app/phone.dart';
import 'package:smolflock_app/phone_model.dart';
import 'package:smolflock_app/settings.dart';

import 'fakes.dart';

void main() {
  late Directory folder;
  late Settings settings;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('smolflock');
    settings = Settings.load(folder);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  ChatStore store() => ChatStore(Directory('${folder.path}/chats'));

  /// A model on this device that answers with [engine].
  LocalModel modelWith(
    FakeEngine engine, {
    Duration unloadAfter = const Duration(minutes: 3),
  }) {
    final files = ModelStore(folder);
    files.file(phoneModels.first).writeAsStringSync('');
    settings.modelId = phoneModels.first.id;
    return LocalModel(
      settings: settings,
      store: files,
      load: (_) async => engine,
      unloadAfter: unloadAfter,
    );
  }

  group('conversations', () {
    FlockChat chatWith(List<Worker> workers) =>
        FlockChat(store: store(), settings: settings, partners: () => workers);

    test('are answered, kept and can be continued later', () async {
      final engine = FakeEngine(reply: 'Dhaka is the capital.');
      final chat = chatWith([LocalWorker(engine, name: 'Mac')]);
      await chat.send('  Capital of Bangladesh? ');
      expect(chat.current.turns.last.text, 'Dhaka is the capital.');
      expect(chat.current.turns.last.device, 'Mac');

      final later = chatWith([LocalWorker(engine)]);
      expect(later.history.single.title, 'Capital of Bangladesh?');
      later.open(later.history.single);
      await later.send('And its river?');
      expect(
        [for (final m in engine.asked!.messages) m.text],
        [
          chatInstructions,
          'Capital of Bangladesh?',
          'Dhaka is the capital.',
          'And its river?',
        ],
      );
      later.delete(later.history.single);
      expect(chatWith([]).history, isEmpty);
    });

    test('keep what was written when stopped', () async {
      final engine = FakeEngine(
        reply: 'one two',
        hold: Completer<void>().future,
      );
      final chat = chatWith([LocalWorker(engine)]);
      final sent = chat.send('Count');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(chat.isWriting, isTrue);
      chat.stop();
      await sent;
      expect(chat.isWriting, isFalse);
      expect(chat.current.turns.last.text, 'one two');
    });

    test('explain a failure and can try again', () async {
      final workers = <Worker>[];
      final chat = chatWith(workers);
      await chat.send('Hello');
      expect(chat.current.turns.last.problem, isNotNull);
      workers.add(LocalWorker(FakeEngine(reply: 'Hi there')));
      await chat.retry();
      expect(chat.current.turns, hasLength(2));
      expect(chat.current.turns.last.text, 'Hi there');
      expect(chat.current.turns.last.problem, isNull);
    });

    test('go to the chosen device, or another if it is away', () {
      final workers = <Worker>[
        LocalWorker(FakeEngine(), name: 'big'),
        LocalWorker(FakeEngine(), name: 'small'),
      ];
      final chat = chatWith(workers);
      expect(chat.order.first.name, 'big');
      chat.choose('small');
      expect([for (final w in chat.order) w.name], ['small', 'big']);
      workers.removeLast();
      expect([for (final w in chat.order) w.name], ['big']);
    });

    test('survive a damaged file', () {
      final s = store()..folder.createSync();
      File('${s.folder.path}/1.json').writeAsStringSync('{"turns": [1');
      File('${s.folder.path}/2.json').writeAsStringSync('{"turns": [{}]}');
      File(
        '${s.folder.path}/3.json',
      ).writeAsStringSync('{"updated": "2026-12-12", "turns": [{"role": 1}]}');
      expect(s.load(), isEmpty);
    });
  });

  group('the model on this device', () {
    test('is loaded once and does one thing at a time', () async {
      final engine = FakeEngine();
      final model = modelWith(engine);
      final (lent, chat) = await (model.borrow(), model.borrow()).wait;
      await Future.wait([
        for (var i = 0; i < 3; i++)
          lent.run(
            Job(id: '$i', prompt: ''),
            seed: 1,
            cancel: CancelToken(),
          ),
        (chat as ChatEngine)
            .chat(const ChatRequest([]), cancel: CancelToken())
            .drain<void>(),
      ]);
      expect(engine.mostBusy, 1);
      await lent.dispose();
      await chat.dispose();
      model.dispose();
    });

    test('leaves the memory when nobody needs it', () async {
      final engine = FakeEngine();
      final model = modelWith(
        engine,
        unloadAfter: const Duration(milliseconds: 50),
      );
      final first = await model.borrow();
      final second = await model.borrow();
      await first.dispose();
      await first.dispose(); // Giving back twice counts once.
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(engine.disposed, isFalse);
      await second.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(engine.disposed, isTrue);
    });

    test('can be tried again after it failed to load', () async {
      final files = ModelStore(folder);
      files.file(phoneModels.first).writeAsStringSync('');
      settings.modelId = phoneModels.first.id;
      var broken = true;
      final model = LocalModel(
        settings: settings,
        store: files,
        load: (_) async =>
            broken ? throw EngineException('no memory') : FakeEngine(),
      );
      await expectLater(model.borrow(), throwsA(isA<EngineException>()));
      broken = false;
      await (await model.borrow()).dispose();
      model.dispose();
    });
  });

  test('formulas become plain text, and money stays money', () {
    expect(
      plainFormulas(r'Let $P$ be $100\% - 20\% = 80\%$.'),
      'Let P be 100% - 20% = 80%.',
    );
    expect(
      plainFormulas(r'$$ \text{Price} = \frac{800}{0.80} \times 1 $$'),
      'Price = 800/0.80 × 1',
    );
    for (final same in [
      r'It costs $5 and $6 today.',
      r'From $5 to $10.',
      r'Run `echo $A$B` now.',
      '```\necho \$A\$B\n```',
    ]) {
      expect(plainFormulas(same), same);
    }
  });

  testWidgets('a person chats, and nothing is loaded from the internet', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 760)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final engine = FakeEngine(
      reply:
          '**Sure.** See ![a cat](https://example.com/spy.png) and '
          '[this](https://example.com).\n\n```\ncode here\n```',
    );
    final model = modelWith(engine);
    final key = (await tester.runAsync(FlockKey.generate))!;
    await tester.pumpWidget(
      SmolFlockApp(
        settings: settings,
        lender: Lender(phone: Computer(), settings: settings, announce: false),
        model: model,
        chats: store(),
        initialKey: key,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('What can I do for you?'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Show me a cat');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Show me a cat'), findsWidgets);
    expect(find.textContaining('Sure.', findRichText: true), findsWidgets);
    expect(find.textContaining('code here', findRichText: true), findsWidgets);
    // The picture is only its description.
    expect(find.text('a cat'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.text('This computer'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });
}
