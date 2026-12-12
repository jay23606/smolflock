import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';

void main() {
  test('a join code survives being retyped carelessly', () async {
    final key = await FlockKey.generate();
    final sloppy = key.joinCode.toLowerCase().replaceAll('-', ' ');
    expect(await FlockKey.parse(sloppy), key);
    expect(
      await FlockKey.parse(
        key.joinCode.replaceAll('0', 'O').replaceAll('1', 'l'),
      ),
      key,
    );
  });

  test('keys are different every time', () async {
    final codes = {
      for (var i = 0; i < 50; i++) (await FlockKey.generate()).joinCode,
    };
    expect(codes, hasLength(50));
  });

  test('most typing mistakes are caught', () async {
    final code = (await FlockKey.generate()).joinCode;
    var caught = 0;
    for (var i = 0; i < code.length; i++) {
      if (code[i] == '-') continue;
      final wrong = code.replaceRange(i, i + 1, code[i] == 'X' ? 'Y' : 'X');
      try {
        await FlockKey.parse(wrong);
      } on FormatException {
        caught++;
      }
    }
    // One check character misses 1 in 32 on average.
    expect(caught, greaterThanOrEqualTo(20));
  });

  test('rejects text that is not a code', () {
    expect(FlockKey.parse('hello'), throwsFormatException);
    expect(FlockKey.parse('U' * 25), throwsFormatException);
  });

  test('does not print its secret', () async {
    final key = await FlockKey.generate();
    expect('$key', isNot(contains(key.joinCode)));
    expect(key.joinCode, isNot(contains(key.tag)));
  });
}
