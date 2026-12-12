import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/lender.dart';
import 'package:smolflock_app/main.dart';
import 'package:smolflock_app/phone_model.dart';
import 'package:smolflock_app/settings.dart';

import 'fakes.dart';

void main() {
  late Directory folder;
  late Settings settings;
  late FakePhone phone;
  late FlockKey key;

  Future<void> open(WidgetTester tester, {required bool joined}) async {
    // A small phone with large text: the hardest layout.
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.runAsync(() async {
      folder = await Directory.systemTemp.createTemp('smolflock');
      key = await FlockKey.generate();
    });
    addTearDown(() => folder.deleteSync(recursive: true));
    settings = Settings.load(folder);
    phone = FakePhone();
    await tester.pumpWidget(
      SmolFlockApp(
        settings: settings,
        lender: Lender(phone: phone, settings: settings, announce: false),
        store: ModelStore(folder),
        initialKey: joined ? key : null,
      ),
    );
    phone.set();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('a phone joins by typing the code', (tester) async {
    await open(tester, joined: false);
    await tester.scrollUntilVisible(find.text('Type it instead'), 100);
    await tester.tap(find.text('Type it instead'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'ABC');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.textContaining('25 characters'), findsOneWidget);

    await tester.enterText(find.byType(TextField), key.joinCode.toLowerCase());
    await tester.runAsync(() async {
      await tester.tap(find.text('Join'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text('Choose a model to start'), findsOneWidget);
    expect(settings.joinCode, key.joinCode);
  });

  testWidgets('every part of the home screen fits', (tester) async {
    await open(tester, joined: true);
    expect(find.text('Resting'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('jobs so far'), 200);
    expect(find.text('80%'), findsOneWidget);
  });

  testWidgets('the models can be seen before a download', (tester) async {
    await open(tester, joined: true);
    await tester.scrollUntilVisible(find.text('Choose a model to start'), 100);
    await tester.tap(find.text('Choose a model to start'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a model'), findsOneWidget);
    expect(find.textContaining('533 MB'), findsOneWidget);
  });

  testWidgets('leaving forgets the code', (tester) async {
    await open(tester, joined: true);
    settings.joinCode = key.joinCode;
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave this flock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(settings.joinCode, isNull);
    expect(find.text('Scan the join code'), findsOneWidget);
  });
}
