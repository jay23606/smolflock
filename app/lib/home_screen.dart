import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'flock_bird.dart';
import 'lender.dart';
import 'phone.dart';
import 'phone_engine.dart';
import 'phone_model.dart';
import 'practice_engine.dart';
import 'settings.dart';
import 'work.dart';
import 'work_panel.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.flockKey,
    required this.settings,
    required this.lender,
    required this.store,
    required this.onLeave,
  });

  final FlockKey flockKey;
  final Settings settings;
  final Lender lender;
  final ModelStore store;
  final VoidCallback onLeave;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PhoneModel? _downloading;
  double _progress = 0;
  String? _problem;
  StreamSubscription<double>? _download;

  late final _work = FlockWork(
    flockKey: widget.flockKey,
    lender: widget.lender,
    discover: widget.lender.announce,
  );

  Lender get _lender => widget.lender;
  String get _noun => _lender.phone.noun;
  bool get _handheld => _lender.phone.isHandheld;

  /// The chosen model, if it is on this phone.
  PhoneModel? get _model {
    for (final model in phoneModels) {
      if (model.id == widget.settings.modelId && widget.store.has(model)) {
        return model;
      }
    }
    return null;
  }

  /// Debug builds can try everything else without a download.
  bool get _practice =>
      kDebugMode && widget.settings.modelId == PracticeEngine.id;

  @override
  void dispose() {
    unawaited(_download?.cancel());
    _work.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_lender.isOn) {
      unawaited(_lender.stop());
      return;
    }
    final model = _model;
    if (model == null && !_practice) {
      unawaited(_chooseModel());
      return;
    }
    unawaited(
      _lender.start(
        widget.flockKey,
        () async => model == null
            ? PracticeEngine()
            : await PhoneEngine.load(widget.store.file(model), model.name),
      ),
    );
  }

  Future<void> _chooseModel() async {
    final choice = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ModelSheet(store: widget.store, current: _model),
    );
    if (choice == null || !mounted) return;
    if (_lender.isOn) await _lender.stop();
    if (choice is! PhoneModel) {
      setState(() => widget.settings.modelId = PracticeEngine.id);
    } else if (widget.store.has(choice)) {
      setState(() => widget.settings.modelId = choice.id);
    } else {
      _startDownload(choice);
    }
  }

  void _startDownload(PhoneModel model) {
    unawaited(_download?.cancel());
    setState(() {
      _downloading = model;
      _progress = 0;
      _problem = null;
    });
    _download = widget.store
        .download(model)
        .listen(
          (progress) => setState(() => _progress = progress),
          onError: (Object e) => setState(() => _problem = '$e'),
          onDone: () {
            if (!widget.store.has(model)) return;
            setState(() {
              widget.settings.modelId = model.id;
              _downloading = null;
            });
          },
          cancelOnError: true,
        );
  }

  Future<void> _showCode() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CodeSheet(flockKey: widget.flockKey),
  );

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave this flock?'),
        content: Text(
          'This $_noun stops helping. You can join again with the code. '
          'Downloaded models stay here.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave ?? false) widget.onLeave();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _lender,
    builder: (context, _) {
      final text = Theme.of(context).textTheme;
      final status = _lender.status;
      final problem = _lender.problem;
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 24,
          title: const Text(
            'SmolFlock',
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.6),
          ),
          actions: [
            PopupMenuButton<VoidCallback>(
              tooltip: 'More',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _showCode,
                  child: const Text('Add another device'),
                ),
                PopupMenuItem(
                  value: _confirmLeave,
                  child: const Text('Leave this flock'),
                ),
              ],
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => box.maxWidth < 860
                ? _centered(_lendPane(text, status, problem, withWork: true))
                : Row(
                    children: [
                      SizedBox(
                        width: 400,
                        child: _lendPane(
                          text,
                          status,
                          problem,
                          withWork: false,
                        ),
                      ),
                      const VerticalDivider(width: 1, color: Brand.line),
                      Expanded(child: _centered(_workPanel())),
                    ],
                  ),
          ),
        ),
      );
    },
  );

  static Widget _centered(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: child,
    ),
  );

  Widget _workPanel() => WorkPanel(
    work: _work,
    noDevicesHint:
        'No device is helping yet. Lend this $_noun, or choose "Add another '
        'device" in the menu.',
  );

  Future<void> _openWork() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => DecoratedBox(
        decoration: Brand.background,
        child: Scaffold(
          appBar: AppBar(),
          body: SafeArea(child: _centered(_workPanel())),
        ),
      ),
    ),
  );

  Widget _lendPane(
    TextTheme text,
    PhoneStatus? status,
    String? problem, {
    required bool withWork,
  }) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
    children: [
      const SizedBox(height: 12),
      Center(child: _LivingBird(state: _lender.state)),
      const SizedBox(height: 28),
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
      if (problem != null) ...[const SizedBox(height: 16), _Notice(problem)],
      const SizedBox(height: 28),
      if (_lender.isOn)
        OutlinedButton(onPressed: _toggle, child: Text('Take this $_noun back'))
      else
        FilledButton(
          onPressed: _downloading == null ? _toggle : null,
          child: Text(
            _model == null && !_practice
                ? 'Choose a model to start'
                : 'Lend this $_noun',
          ),
        ),
      const SizedBox(height: 24),
      if (withWork) ...[
        _Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 4,
            ),
            title: const Text('Give your flock work'),
            subtitle: const Text('Summarize, translate, label, extract'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openWork,
          ),
        ),
        const SizedBox(height: 12),
      ],
      _modelCard(),
      if (_handheld) ...[
        const SizedBox(height: 12),
        _Card(
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 4,
            ),
            title: const Text('Only while charging'),
            subtitle: const Text('Recommended. Saves the battery.'),
            value: widget.settings.onlyWhileCharging,
            onChanged: (value) {
              setState(() => widget.settings.onlyWhileCharging = value);
              _lender.rulesChanged();
            },
          ),
        ),
      ],
      const SizedBox(height: 12),
      if (status != null && _handheld)
        _Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Row(
              children: [
                _Fact(
                  '${status.battery}%',
                  status.charging ? 'charging' : 'battery',
                ),
                _Fact('${status.celsius.round()}°C', 'temperature'),
                _Fact('${widget.settings.jobsDone}', 'jobs so far'),
              ],
            ),
          ),
        ),
    ],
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

  Widget _modelCard() {
    if (_downloading case final model?) {
      return _Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _problem == null
                    ? 'Downloading ${model.name}'
                    : 'Download paused',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: _progress,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
                backgroundColor: Brand.line,
              ),
              const SizedBox(height: 10),
              Text(
                _problem ??
                    (_progress >= 0.998
                        ? 'Checking the file'
                        : '${(_progress * 100).round()}% of ${model.size}'),
                style: const TextStyle(color: Brand.mist),
              ),
              Wrap(
                spacing: 8,
                children: [
                  if (_problem != null)
                    TextButton(
                      onPressed: () => _startDownload(model),
                      child: const Text('Continue'),
                    ),
                  TextButton(
                    onPressed: () {
                      unawaited(_download?.cancel());
                      setState(() => _downloading = null);
                    },
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final model = _model;
    return _Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        title: Text(
          _practice ? PracticeEngine.title : model?.name ?? 'No model yet',
        ),
        subtitle: Text(
          _practice
              ? 'Debug builds only. Gives no real answers.'
              : model == null
              ? 'This $_noun needs one to help.'
              : 'On this $_noun · ${model.size}',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _chooseModel,
      ),
    );
  }
}

/// The bird sleeps, wakes up and flies with the state of the phone.
class _LivingBird extends StatefulWidget {
  const _LivingBird({required this.state});

  final LendingState state;

  @override
  State<_LivingBird> createState() => _LivingBirdState();
}

class _LivingBirdState extends State<_LivingBird>
    with SingleTickerProviderStateMixin {
  late final _wings = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool get _flies =>
      widget.state == LendingState.working ||
      widget.state == LendingState.starting;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fly();
  }

  @override
  void didUpdateWidget(_LivingBird old) {
    super.didUpdateWidget(old);
    _fly();
  }

  void _fly() {
    if (_flies && !MediaQuery.disableAnimationsOf(context)) {
      if (!_wings.isAnimating) unawaited(_wings.repeat());
    } else {
      // Finish the last beat, so the birds do not jump.
      unawaited(_wings.animateTo(1));
    }
  }

  @override
  void dispose() {
    _wings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final awake = switch (widget.state) {
      LendingState.off || LendingState.resting => 0.0,
      _ => 1.0,
    };
    return ExcludeSemantics(
      child: TweenAnimationBuilder(
        tween: Tween(begin: awake, end: awake),
        duration: const Duration(milliseconds: 500),
        builder: (_, awake, _) => AnimatedBuilder(
          animation: _wings,
          builder: (_, _) =>
              FlockBird(size: 168, awake: awake, beat: _wings.value),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Brand.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: Brand.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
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

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Brand.coral),
    ),
    child: Text(text),
  );
}

class _ModelSheet extends StatefulWidget {
  const _ModelSheet({required this.store, required this.current});

  final ModelStore store;
  final PhoneModel? current;

  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    children: [
      Text(
        'Choose a model',
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      const Text(
        'Downloaded once from Hugging Face. After that it works without '
        'internet.',
        style: TextStyle(color: Brand.mist),
      ),
      const SizedBox(height: 16),
      for (final model in phoneModels) ...[
        _Card(
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
            title: Text(
              model.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('${model.advice}\n${model.size} · ${model.license}'),
            trailing: !widget.store.has(model)
                ? const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(Icons.download_rounded, color: Brand.sun),
                  )
                : widget.current?.id == model.id
                ? const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(Icons.check_circle_rounded, color: Brand.sun),
                  )
                : IconButton(
                    tooltip: 'Remove ${model.name}',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () async {
                      await widget.store.delete(model);
                      if (mounted) setState(() {});
                    },
                  ),
            onTap: () => Navigator.of(context).pop(model),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (kDebugMode)
        TextButton(
          onPressed: () => Navigator.of(context).pop(PracticeEngine.id),
          child: const Text('Use the practice model (debug build)'),
        ),
    ],
  );
}

class _CodeSheet extends StatelessWidget {
  const _CodeSheet({required this.flockKey});

  final FlockKey flockKey;

  @override
  Widget build(BuildContext context) {
    final modules = qrModules(flockKey.link);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
      children: [
        Text(
          'Add another device',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 20),
        Center(
          child: Container(
            width: 232,
            height: 232,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: CustomPaint(painter: _QrPainter(modules)),
          ),
        ),
        const SizedBox(height: 20),
        SelectableText(
          flockKey.joinCode,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        const SizedBox(height: 12),
        const Text(
          'Treat this code like a password. Anyone who has it can read the '
          'jobs you send and use your devices.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Brand.mist),
        ),
      ],
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.modules);

  final List<List<bool>> modules;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / modules.length;
    final paint = Paint()
      ..color = Brand.ink
      ..isAntiAlias = false;
    for (final (y, row) in modules.indexed) {
      for (final (x, dark) in row.indexed) {
        if (dark) {
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell + 0.4, cell + 0.4),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.modules != modules;
}
