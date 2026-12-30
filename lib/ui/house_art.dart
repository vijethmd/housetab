import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// A house at night with one lit window per person, in that person's colour.
/// Windows come on one after another, so a new housemate lights a new one.
class HouseArt extends StatelessWidget {
  const HouseArt({super.key, required this.lit, this.width = 132});

  final List<Color> lit;
  final double width;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: lit.length.toDouble()),
        duration: still ? Duration.zero : Duration(milliseconds: 200 + 160 * lit.length),
        builder: (context, on, _) => CustomPaint(
          size: Size(width, width * 0.86),
          painter: HousePainter(lit: lit, on: on),
        ),
      ),
    );
  }
}

class HousePainter extends CustomPainter {
  const HousePainter({required this.lit, required this.on});

  final List<Color> lit;

  /// How many windows are on; fractions are part-way through lighting up.
  final double on;

  @override
  void paint(Canvas canvas, Size size) {
    // The upper floor has one window per column. Downstairs the door takes the
    // middle column's place.
    final columns = math.max(3, ((lit.length + 1) / 2).ceil());
    final cell = size.width * 0.84 / columns;
    final wall = Rect.fromLTRB(size.width * 0.08, size.height * 0.40, size.width * 0.92, size.height);
    final paint = Paint()..isAntiAlias = true;

    // Chimney, then roof, then wall.
    paint.color = Palette.nightWall;
    canvas.drawRect(
      Rect.fromLTRB(size.width * 0.70, size.height * 0.06, size.width * 0.79, size.height * 0.34),
      paint,
    );
    paint.color = Palette.nightRoof;
    canvas.drawPath(
      Path()
        ..moveTo(size.width / 2, 0)
        ..lineTo(size.width, wall.top)
        ..lineTo(0, wall.top)
        ..close(),
      paint,
    );
    paint.color = Palette.nightWall;
    canvas.drawRect(wall, paint);

    final rowHeight = wall.height / 2;
    final side = math.min(cell * 0.56, rowHeight * 0.62);
    final doorColumn = columns ~/ 2;
    var index = 0;
    for (var row = 0; row < 2; row++) {
      for (var column = 0; column < columns; column++) {
        final x = wall.left + cell * (column + 0.5);
        if (row == 1 && column == doorColumn) {
          paint.color = Palette.nightDark;
          final door = Rect.fromLTRB(
            x - side * 0.42,
            wall.bottom - rowHeight * 0.74,
            x + side * 0.42,
            wall.bottom,
          );
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              door,
              topLeft: const Radius.circular(3),
              topRight: const Radius.circular(3),
            ),
            paint,
          );
          paint.color = Palette.nightMuted;
          canvas.drawCircle(Offset(door.right - side * 0.2, door.center.dy + 1), side * 0.06, paint);
          continue;
        }
        final glow = index < lit.length ? (on - index).clamp(0.0, 1.0) : 0.0;
        final pane = Rect.fromCenter(
          center: Offset(x, wall.top + rowHeight * (row + 0.5) + (row == 0 ? 2 : -2)),
          width: side,
          height: side,
        );
        paint.color = glow == 0 ? Palette.nightDark : Color.lerp(Palette.nightDark, lit[index], glow)!;
        canvas.drawRRect(RRect.fromRectAndRadius(pane, const Radius.circular(2)), paint);
        // Window frame.
        paint.color = Palette.nightWall;
        final frame = math.max(1.2, side * 0.08);
        canvas.drawRect(Rect.fromCenter(center: pane.center, width: frame, height: side), paint);
        canvas.drawRect(Rect.fromCenter(center: pane.center, width: side, height: frame), paint);
        index++;
      }
    }
  }

  @override
  bool shouldRepaint(HousePainter old) => old.on != on || old.lit != lit;
}

/// The evening sky the house stands under. The stars keep clear of the text:
/// to both sides of a centred house, or above one that stands on the right.
class NightSky extends StatelessWidget {
  const NightSky({super.key, this.houseOnRight = false, required this.child});

  final bool houseOnRight;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.night,
    child: CustomPaint(painter: _Stars(houseOnRight ? _overRight : _bothSides), child: child),
  );

  static const _bothSides = [
    (0.06, 0.50, 1.2), (0.13, 0.72, 0.8), (0.21, 0.56, 1.0), (0.25, 0.80, 0.8), //
    (0.76, 0.60, 0.9), (0.83, 0.48, 1.2), (0.90, 0.70, 0.8), (0.95, 0.54, 1.0),
  ];
  static const _overRight = [
    (0.55, 0.42, 1.0), (0.62, 0.58, 0.8), (0.66, 0.44, 1.2), (0.73, 0.52, 0.8), //
    (0.88, 0.46, 1.1), (0.96, 0.56, 0.8), (0.58, 0.74, 0.8),
  ];
}

class _Stars extends CustomPainter {
  const _Stars(this.places);

  /// Across, down (both as a share of the sky) and size.
  final List<(double, double, double)> places;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Palette.nightMuted.withValues(alpha: 0.5);
    for (final (x, y, r) in places) {
      canvas.drawCircle(Offset(size.width * x, size.height * y), r, paint);
    }
  }

  @override
  bool shouldRepaint(_Stars old) => old.places != places;
}
