import 'package:flutter/services.dart';

/// Battery and heat, as Android reports them.
class PhoneStatus {
  const PhoneStatus({
    required this.battery,
    required this.charging,
    required this.celsius,
    this.heat = 0,
  });

  /// From 0 to 100.
  final int battery;
  final bool charging;

  /// The temperature of the battery.
  final double celsius;

  /// Android's thermal status: 0 is none, 3 is severe, 6 is shutdown.
  final int heat;
}

/// Decides when the phone may work, so that lending it never harms it.
class LendingRules {
  const LendingRules({this.onlyWhileCharging = true});

  final bool onlyWhileCharging;

  static const coolingDown = 'Cooling down';

  static const _tooWarm = 43.0;
  static const _coolAgain = 39.5;
  static const _severe = 3;
  static const _lowBattery = 30;

  /// Why the phone must rest, or null if it may work.
  ///
  /// A phone that is already [cooling] has to get well below the limit first;
  /// otherwise it would stop and start all the time.
  String? reasonToRest(PhoneStatus? status, {bool cooling = false}) {
    if (status == null) return 'Reading the battery';
    final limit = cooling ? _coolAgain : _tooWarm;
    if (status.heat >= (cooling ? _severe - 1 : _severe) ||
        status.celsius >= limit) {
      return coolingDown;
    }
    if (onlyWhileCharging && !status.charging) return 'Waiting for a charger';
    if (!status.charging && status.battery < _lowBattery) {
      return 'Battery below $_lowBattery%';
    }
    return null;
  }
}

/// What the app needs from Android. Tests replace it.
abstract interface class Phone {
  /// A null stands for a tap on Stop in the notification.
  Stream<PhoneStatus?> get status;
  Future<String> name();
  Future<void> askToNotify();
  Future<void> keepAwake(String notification);
  Future<void> letSleep();
}

class AndroidPhone implements Phone {
  static const _lending = MethodChannel('smolflock/lending');
  static const _status = EventChannel('smolflock/status');

  @override
  late final Stream<PhoneStatus?> status = _status.receiveBroadcastStream().map(
    (event) => switch (event) {
      {
        'battery': final int battery,
        'charging': final bool charging,
        'celsius': final double celsius,
        'heat': final int heat,
      } =>
        PhoneStatus(
          battery: battery,
          charging: charging,
          celsius: celsius,
          heat: heat,
        ),
      _ => null,
    },
  );

  @override
  Future<String> name() async =>
      await _lending.invokeMethod<String>('phoneName') ?? 'phone';

  @override
  Future<void> askToNotify() => _lending.invokeMethod('askToNotify');

  @override
  Future<void> keepAwake(String notification) =>
      _lending.invokeMethod('start', {'text': notification});

  @override
  Future<void> letSleep() => _lending.invokeMethod('stop');
}
