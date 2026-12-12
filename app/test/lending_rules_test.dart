import 'package:flutter_test/flutter_test.dart';
import 'package:smolflock_app/phone.dart';

PhoneStatus _phone({
  int battery = 80,
  bool charging = true,
  double celsius = 30,
  int heat = 0,
}) => PhoneStatus(
  battery: battery,
  charging: charging,
  celsius: celsius,
  heat: heat,
);

void main() {
  const careful = LendingRules();
  const anywhere = LendingRules(onlyWhileCharging: false);

  test('works on a charger', () {
    expect(careful.reasonToRest(_phone()), isNull);
    expect(careful.reasonToRest(_phone(battery: 5)), isNull);
  });

  test('rests without one, unless the user allows it', () {
    final unplugged = _phone(charging: false);
    expect(careful.reasonToRest(unplugged), contains('charger'));
    expect(anywhere.reasonToRest(unplugged), isNull);
  });

  test('never drains the battery', () {
    final low = _phone(charging: false, battery: 29);
    expect(anywhere.reasonToRest(low), contains('30%'));
  });

  test('rests when hot, even on a charger', () {
    for (final hot in [_phone(celsius: 43), _phone(heat: 3)]) {
      expect(careful.reasonToRest(hot), LendingRules.coolingDown);
      expect(anywhere.reasonToRest(hot), LendingRules.coolingDown);
    }
  });

  test('cools down well before it starts again', () {
    final warm = _phone(celsius: 41);
    expect(careful.reasonToRest(warm), isNull);
    expect(careful.reasonToRest(warm, cooling: true), isNotNull);
    expect(careful.reasonToRest(_phone(celsius: 39), cooling: true), isNull);
  });

  test('does not work before the battery is known', () {
    expect(careful.reasonToRest(null), isNotNull);
  });
}
