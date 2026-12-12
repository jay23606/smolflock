import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'flock_bird.dart';
import 'lender.dart';

/// The bird sleeps, wakes up and flies with the state of the device.
class LivingBird extends StatelessWidget {
  const LivingBird({super.key, required this.state});

  final LendingState state;

  @override
  Widget build(BuildContext context) => FlyingBird(
    size: 150,
    flies: state == LendingState.working || state == LendingState.starting,
    awake: state != LendingState.off && state != LendingState.resting,
  );
}

/// A bird that can fly.
class FlyingBird extends StatefulWidget {
  const FlyingBird({
    super.key,
    required this.size,
    required this.flies,
    this.awake = true,
  });

  final double size;
  final bool flies;
  final bool awake;

  @override
  State<FlyingBird> createState() => _FlyingBirdState();
}

class _FlyingBirdState extends State<FlyingBird>
    with SingleTickerProviderStateMixin {
  late final _wings = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fly();
  }

  @override
  void didUpdateWidget(FlyingBird old) {
    super.didUpdateWidget(old);
    _fly();
  }

  void _fly() {
    if (widget.flies && !MediaQuery.disableAnimationsOf(context)) {
      if (!_wings.isAnimating) unawaited(_wings.repeat());
    } else if (_wings.value != 0) {
      // Finish the last beat, so the birds do not jump.
      unawaited(
        _wings.animateTo(1).then((_) {
          if (mounted && !widget.flies) _wings.value = 0;
        }),
      );
    }
  }

  @override
  void dispose() {
    _wings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final awake = widget.awake ? 1.0 : 0.0;
    return ExcludeSemantics(
      child: TweenAnimationBuilder(
        tween: Tween(begin: awake, end: awake),
        duration: const Duration(milliseconds: 500),
        builder: (_, awake, _) => AnimatedBuilder(
          animation: _wings,
          builder: (_, _) =>
              FlockBird(size: widget.size, awake: awake, beat: _wings.value),
        ),
      ),
    );
  }
}

/// The background of everything that can be tapped.
class BrandCard extends StatelessWidget {
  const BrandCard({super.key, required this.child});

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

/// Something went wrong.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key});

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

/// The join code, to scan or to type.
class CodeSheet extends StatelessWidget {
  const CodeSheet({super.key, required this.invite});

  final FlockInvite invite;

  @override
  Widget build(BuildContext context) {
    final modules = qrModules(invite.link);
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
        const SizedBox(height: 8),
        const Text(
          'Open SmolFlock there, choose "Join my other devices" and scan this.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Brand.mist),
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
          invite.key.joinCode,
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
