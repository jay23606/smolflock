import 'package:smolflock/smolflock.dart';

import 'phone_engine.dart';

/// Stands in for a model in debug builds, so the rest of the app can be tried
/// without a download. Its answers mean nothing.
class PracticeEngine extends SimulatedEngine implements DisposableEngine {
  PracticeEngine() : super(name: title, delay: const Duration(seconds: 1));

  static const id = 'practice';
  static const title = 'Practice model';

  @override
  Future<void> dispose() async {}
}
