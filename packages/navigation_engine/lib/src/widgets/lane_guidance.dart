import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/widgets/maneuver_icon.dart';

/// The lanes of the road from left to right, with the ones to take
/// highlighted.
///
/// {@category Widgets}
class const LaneGuidance({
  /// The lanes from left to right.
  required final List<Lane> lanes,

  super.key,

  /// The side that traffic drives on, which tells the direction of a U-turn.
  final DrivingSide drivingSide = .right,

  /// The width and height of a lane.
  final double size = 32,

  /// The color of the arrows. Those of other lanes are fainter.
  final Color color = const Color(0xFFFFFFFF),
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Wrap(
    // As on the road, in every language.
    textDirection: .ltr,
    spacing: 8,
    children: [
      for (final lane in lanes)
        CustomPaint(
          size: .square(size),
          painter: _LanePainter(
            lane: lane,
            leftHand: drivingSide == .left,
            color: color,
          ),
        ),
    ],
  );
}

class const _LanePainter({
  required final Lane lane,
  required final bool leftHand,
  required final Color color,
}) extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final faint = color.withValues(alpha: color.a * 0.35);
    final active = lane.isActive
        ? lane.activeDirection ?? lane.directions.firstOrNull
        : null;
    for (final direction in lane.directions) {
      if (direction != active) _paintArrow(canvas, direction, faint);
    }
    // On top of the others, which share its stem.
    if (active != null) _paintArrow(canvas, active, color);
  }

  void _paintArrow(Canvas canvas, String direction, Color color) =>
      paintTurnArrow(
        canvas,
        angle: maneuverAngle(_modifiers[direction]),
        color: color,
        leftHand: leftHand,
        strokeWidth: 2.2,
        // All directions share the stem.
        stem: 12,
      );

  static final Map<String, ManeuverModifier> _modifiers = {
    for (final modifier in ManeuverModifier.values) modifier.osrmName: modifier,
  };

  @override
  bool shouldRepaint(_LanePainter old) =>
      lane != old.lane || leftHand != old.leftHand || color != old.color;
}
