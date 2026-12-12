import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'flock_bird.dart';
import 'lender.dart';
import 'link.dart';
import 'model_setup.dart';
import 'widgets.dart';

/// Lends this device and shows the others.
class DevicesScreen extends StatelessWidget {
  const DevicesScreen({
    super.key,
    required this.link,
    required this.setup,
    required this.onAdd,
  });

  final FlockLink link;
  final ModelSetup setup;

  /// Shows the code for another device.
  final VoidCallback onAdd;

  Lender get _lender => link.lender;
  String get _noun => _lender.phone.noun;

  void _toggle(BuildContext context) {
    if (_lender.isOn) {
      unawaited(_lender.stop());
    } else if (!link.model.isReady) {
      unawaited(setup.ask(context));
    } else {
      unawaited(_lender.start(link.flockKey, link.model.borrow));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([link, _lender, link.model, setup]),
    builder: (context, _) {
      final text = Theme.of(context).textTheme;
      final status = _lender.status;
      final problem = _lender.problem ?? link.problem;
      final handheld = _lender.phone.isHandheld;
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          Center(child: LivingBird(state: _lender.state)),
          const SizedBox(height: 24),
          Text(
            _lender.message,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            _summary(),
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: Brand.mist),
          ),
          if (problem != null) ...[const SizedBox(height: 16), Notice(problem)],
          const SizedBox(height: 24),
          if (_lender.isOn)
            OutlinedButton(
              onPressed: () => _toggle(context),
              child: Text('Take this $_noun back'),
            )
          else
            FilledButton(
              onPressed: setup.downloading == null
                  ? () => _toggle(context)
                  : null,
              child: Text(
                link.model.isReady
                    ? 'Lend this $_noun'
                    : 'Choose a model to start',
              ),
            ),
          const SizedBox(height: 24),
          ModelCard(setup, noun: _noun),
          const SizedBox(height: 12),
          _Others(link, onAdd: onAdd),
          if (handheld) ...[
            const SizedBox(height: 12),
            BrandCard(
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 4,
                ),
                title: const Text('Lend only while charging'),
                subtitle: const Text('Recommended. Saves the battery.'),
                value: _lender.settings.onlyWhileCharging,
                onChanged: (value) {
                  _lender.settings.onlyWhileCharging = value;
                  _lender.rulesChanged();
                },
              ),
            ),
          ],
          if (status != null && handheld) ...[
            const SizedBox(height: 12),
            BrandCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Row(
                  children: [
                    _Fact(
                      '${status.battery}%',
                      status.charging ? 'charging' : 'battery',
                    ),
                    _Fact('${status.celsius.round()}°C', 'temperature'),
                    _Fact('${_lender.settings.jobsDone}', 'jobs so far'),
                  ],
                ),
              ),
            ),
          ],
        ],
      );
    },
  );

  String _summary() => switch (_lender.state) {
    LendingState.off => 'This $_noun is not lent to your flock.',
    LendingState.starting => 'This can take a moment.',
    LendingState.ready when _lender.jobsNow == 0 =>
      'Your other devices can use this $_noun now.',
    LendingState.resting => 'It continues by itself.',
    _ =>
      '${_lender.jobsNow} ${_lender.jobsNow == 1 ? 'job' : 'jobs'} '
          'done this time',
  };
}

class _Others extends StatelessWidget {
  const _Others(this.link, {required this.onAdd});

  final FlockLink link;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => BrandCard(
    child: Column(
      children: [
        for (final device in link.others)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
            leading: Icon(
              device.isComputer
                  ? Icons.computer_rounded
                  : Icons.smartphone_rounded,
              color: Brand.sky,
            ),
            title: Text(device.name),
            subtitle: Text(device.engineName),
          ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 4,
          ),
          leading: const Icon(Icons.add_rounded, color: Brand.sun),
          title: const Text('Add another device'),
          subtitle: link.others.isEmpty
              ? const Text('Phones and computers you own')
              : null,
          onTap: onAdd,
        ),
      ],
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact(this.value, this.label);

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.mist, fontSize: 13),
        ),
      ],
    ),
  );
}
