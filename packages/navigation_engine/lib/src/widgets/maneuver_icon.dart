import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route.dart';

/// The arrow of a maneuver, drawn in [color].
///
/// {@category Widgets}
class const ManeuverIcon({
  super.key,

  /// The kind of the maneuver.
  final ManeuverType? type,

  /// The direction of the maneuver.
  final ManeuverModifier? modifier,

  /// How many degrees to go around a roundabout.
  final double? roundaboutDegrees,

  /// The side that traffic drives on, which tells the direction of a
  /// roundabout and of a U-turn.
  final DrivingSide drivingSide = .right,

  /// The width and height.
  final double size = 48,

  /// The color of the arrow.
  final Color color = const Color(0xFFFFFFFF),
}) extends StatelessWidget {
  /// Creates the icon of [content].
  new of(
    InstructionContent content, {
    Key? key,
    DrivingSide drivingSide = .right,
    double size = 48,
    Color color = const Color(0xFFFFFFFF),
  }) : this(
         key: key,
         type: content.maneuverType,
         modifier: content.maneuverModifier,
         roundaboutDegrees: content.roundaboutDegrees,
         drivingSide: drivingSide,
         size: size,
         color: color,
       );

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: .square(size),
    painter: _ManeuverPainter(
      type: type,
      modifier: modifier,
      exitDegrees: roundaboutDegrees,
      leftHand: drivingSide == .left,
      color: color,
    ),
  );
}

/// The direction of an arrow in degrees, clockwise from straight on.
double maneuverAngle(ManeuverModifier? modifier) => switch (modifier) {
  null || .straight => 0,
  .slightRight => 45,
  .right => 90,
  .sharpRight => 135,
  .uTurn => 180,
  .sharpLeft => -135,
  .left => -90,
  .slightLeft => -45,
};

/// How far the arrow of a roundabout goes around. [exitDegrees] are those of
/// the routing service.
double roundaboutDegrees(
  double? exitDegrees,
  ManeuverModifier? modifier, {
  required bool leftHand,
}) {
  final angle = maneuverAngle(modifier);
  final degrees = exitDegrees ?? (leftHand ? 180 + angle : 180 - angle);
  // No exit is that close to the entry, so the user turns around.
  return degrees < 20 ? 340 : min(degrees, 340);
}

class const _ManeuverPainter({
  required final ManeuverType? type,
  required final ManeuverModifier? modifier,
  required final double? exitDegrees,
  required final bool leftHand,
  required final Color color,
}) extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // All numbers are for a square of 24 by 24.
    canvas.scale(size.width / 24, size.height / 24);
    switch (type) {
      case .arrive:
        _paintPin(canvas);
      case .roundabout ||
          .rotary ||
          .roundaboutTurn ||
          .exitRoundabout ||
          .exitRotary:
        _paintRoundabout(canvas);
      case .fork || .merge || .offRamp || .onRamp:
        _paintBranch(canvas);
      case _:
        paintTurnArrow(
          canvas,
          angle: maneuverAngle(modifier),
          color: color,
          leftHand: leftHand,
        );
    }
  }

  void _paintPin(Canvas canvas) {
    final pin = Path()
      ..moveTo(12, 22)
      ..cubicTo(7, 16, 5, 13, 5, 9)
      ..arcToPoint(const Offset(19, 9), radius: const Radius.circular(7))
      ..cubicTo(19, 13, 17, 16, 12, 22)
      ..close()
      ..addOval(Rect.fromCircle(center: const Offset(12, 9), radius: 2.6))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(pin, Paint()..color = color);
  }

  /// The road that the user doesn't take goes straight on, faintly.
  void _paintBranch(Canvas canvas) {
    final angle = maneuverAngle(modifier).clamp(-45.0, 45.0);
    if (angle != 0) {
      canvas.drawLine(
        Offset(turnArrowStem(angle), 22),
        Offset(turnArrowStem(angle), 4),
        arrowPaint(color.withValues(alpha: color.a * 0.4)),
      );
    }
    paintTurnArrow(canvas, angle: angle, color: color, leftHand: leftHand);
  }

  void _paintRoundabout(Canvas canvas) {
    const center = Offset(12, 12);
    const radius = 4.2;
    canvas.drawCircle(
      center,
      radius,
      arrowPaint(color.withValues(alpha: color.a * 0.4)),
    );
    final degrees = roundaboutDegrees(
      exitDegrees,
      modifier,
      leftHand: leftHand,
    );
    // The angle that the user enters at, at the bottom of the circle.
    const start = pi / 2;
    final sweep = degrees * pi / 180 * (leftHand ? 1 : -1);
    final end = start + sweep;
    final direction = Offset(cos(end), sin(end));
    final path = Path()
      ..moveTo(12, 23)
      ..lineTo(12, center.dy + radius)
      ..arcTo(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
      );
    final tip = center + direction * 11;
    path.lineTo(tip.dx - direction.dx * 2, tip.dy - direction.dy * 2);
    canvas.drawPath(path, arrowPaint(color));
    paintArrowHead(
      canvas,
      tip: tip,
      direction: direction,
      color: color,
      size: 0.8,
    );
  }

  @override
  bool shouldRepaint(_ManeuverPainter old) =>
      type != old.type ||
      modifier != old.modifier ||
      exitDegrees != old.exitDegrees ||
      leftHand != old.leftHand ||
      color != old.color;
}

/// The stroke of the arrows in a square of 24 by 24.
Paint arrowPaint(Color color, {double width = 2.6}) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Paints an arrow that comes from the bottom of a square of 24 by 24 and
/// turns by [angle] degrees. It starts at [stem], by default so that the arrow
/// is centered.
void paintTurnArrow(
  Canvas canvas, {
  required double angle,
  required Color color,
  bool leftHand = false,
  double strokeWidth = 2.6,
  double? stem,
}) {
  final path = Path();
  final Offset tip;
  final Offset direction;
  if (angle.abs() >= 180) {
    // Right-hand traffic turns around to the left.
    final side = leftHand ? 1.0 : -1.0;
    direction = const Offset(0, 1);
    tip = Offset(12 + side * 5, 18);
    path
      ..moveTo(12 - side * 4, 22)
      ..lineTo(12 - side * 4, 8)
      ..arcToPoint(
        Offset(12 + side * 5, 8),
        radius: const Radius.circular(4.5),
        clockwise: leftHand,
      )
      ..lineTo(tip.dx, tip.dy - 2);
  } else {
    final radians = angle * pi / 180;
    direction = Offset(sin(radians), -cos(radians));
    final start = stem ?? turnArrowStem(angle);
    final bend = Offset(start, switch (angle.abs()) {
      > 90 => 6,
      90 => 10,
      _ => 11,
    });
    tip = angle == 0
        ? Offset(start, 2)
        : bend + direction * (stem == null ? 12 : 11);
    final end = tip - direction * 2;
    path
      ..moveTo(start, 22)
      ..lineTo(start, bend.dy + 3.5)
      ..quadraticBezierTo(
        bend.dx,
        bend.dy,
        bend.dx + direction.dx * 3.5,
        bend.dy + direction.dy * 3.5,
      )
      ..lineTo(end.dx, end.dy);
  }
  canvas.drawPath(path, arrowPaint(color, width: strokeWidth));
  paintArrowHead(canvas, tip: tip, direction: direction, color: color);
}

/// Where an arrow that turns by [angle] degrees starts, from the left of a
/// square of 24 by 24. It moves away from the turn.
double turnArrowStem(double angle) => 12 - sin(angle * pi / 180) * 4;

/// Paints a triangle with its tip at [tip] that points in [direction].
void paintArrowHead(
  Canvas canvas, {
  required Offset tip,
  required Offset direction,
  required Color color,
  double size = 1,
}) {
  final base = tip - direction * 6 * size;
  final side = Offset(-direction.dy, direction.dx) * 4.5 * size;
  canvas.drawPath(
    Path()..addPolygon([tip, base + side, base - side], true),
    Paint()..color = color,
  );
}
