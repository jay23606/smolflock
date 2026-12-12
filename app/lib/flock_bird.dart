import 'dart:math';

import 'package:material_ui/material_ui.dart';

abstract final class Brand {
  static const ink = Color(0xFF0F2233);
  static const night = Color(0xFF0A1724);
  static const dusk = Color(0xFF1D3F59);
  static const card = Color(0xFF132C40);
  static const line = Color(0xFF24445C);
  static const sun = Color(0xFFFFB627);
  static const cream = Color(0xFFFFF4DC);
  static const coral = Color(0xFFFF6B4A);
  static const sky = Color(0xFF7CC6E8);
  static const mist = Color(0xFFA3B8C8);

  static const background = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [dusk, night],
    ),
  );
}

/// The SmolFlock mark: three small birds that make one.
///
/// [awake] goes from 0, asleep and grey, to 1. [beat] goes round from 0 to 1
/// while the phone works, and makes the birds fly.
class FlockBird extends StatelessWidget {
  const FlockBird({super.key, this.size = 120, this.awake = 1, this.beat = 0});

  final double size;
  final double awake;
  final double beat;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _BirdPainter(awake, beat));
}

class _BirdPainter extends CustomPainter {
  _BirdPainter(this.awake, this.beat);

  final double awake;
  final double beat;

  // Centre and size on the 512 grid of docs/assets/icon.svg.
  static const _birds = [
    (Offset(142, 370), 116.0, Brand.sun),
    (Offset(206, 306), 164.0, Brand.cream),
    (Offset(304, 208), 232.0, Brand.coral),
  ];

  static Path _leaf(Offset c, double size) {
    final (h, q) = (size / 2, size * 0.05);
    return Path()
      ..moveTo(c.dx + h - q, c.dy - h)
      ..quadraticBezierTo(c.dx + h, c.dy - h, c.dx + h, c.dy - h + q)
      ..lineTo(c.dx + h, c.dy)
      ..arcToPoint(Offset(c.dx, c.dy + h), radius: Radius.circular(h))
      ..lineTo(c.dx - h + q, c.dy + h)
      ..quadraticBezierTo(c.dx - h, c.dy + h, c.dx - h, c.dy + h - q)
      ..lineTo(c.dx - h, c.dy)
      ..arcToPoint(Offset(c.dx, c.dy - h), radius: Radius.circular(h))
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    // The art covers 84..420 by 92..428.
    canvas
      ..scale(size.width / 336)
      ..translate(-84, -92);
    Color tint(Color c) => Color.lerp(Brand.line, c, awake)!;
    Offset fly(int i) {
      final lift = sin(2 * pi * beat - i * 0.9) * 9;
      return _birds[i].$1 + Offset(lift, -lift);
    }

    for (var i = 0; i < 3; i++) {
      final (_, birdSize, color) = _birds[i];
      var shape = _leaf(fly(i), birdSize);
      if (i < 2) {
        // Leave a gap around the bird in front.
        shape = Path.combine(
          PathOperation.difference,
          shape,
          _leaf(fly(i + 1), _birds[i + 1].$2 + 22),
        );
      }
      canvas.drawPath(shape, Paint()..color = tint(color));
    }
    final (c, h) = (fly(2), _birds[2].$2 / 2);
    final beak = Path()
      ..moveTo(c.dx + h * 0.42, c.dy - h)
      ..lineTo(c.dx + h, c.dy - h)
      ..lineTo(c.dx + h, c.dy - h * 0.42)
      ..close();
    canvas.drawPath(
      Path.combine(PathOperation.intersect, beak, _leaf(c, _birds[2].$2)),
      Paint()..color = Color.lerp(Brand.mist, Brand.sun, awake)!,
    );
    final eye = c + Offset(h * 0.2, -h * 0.2);
    if (awake > 0.5) {
      canvas.drawCircle(eye, h * 0.135, Paint()..color = Brand.ink);
    } else {
      // Asleep.
      canvas.drawArc(
        Rect.fromCircle(center: eye, radius: h * 0.15),
        0.3,
        pi - 0.6,
        false,
        Paint()
          ..color = Brand.mist
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = h * 0.07,
      );
    }
  }

  @override
  bool shouldRepaint(_BirdPainter old) =>
      old.awake != awake || old.beat != beat;
}
