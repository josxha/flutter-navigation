import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/widgets/maneuver_icon.dart';

/// The lanes of the road from left to right, with the ones to take
/// highlighted.
class const LaneGuidance({
  /// The lanes from left to right.
  required final List<Lane> lanes,

  super.key,

  /// The width and height of a lane.
  final double size = 32,

  /// The color of the arrows. Those of other lanes are fainter.
  final Color color = const Color(0xFFFFFFFF),
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final lane in lanes)
        CustomPaint(
          size: .square(size),
          painter: _LanePainter(lane: lane, color: color),
        ),
    ],
  );
}

class const _LanePainter({
  required final Lane lane,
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
        angle: switch (direction) {
          'slight right' => 45,
          'right' => 90,
          'sharp right' => 135,
          'uturn' => 180,
          'sharp left' => -135,
          'left' => -90,
          'slight left' => -45,
          _ => 0,
        },
        color: color,
        strokeWidth: 2.2,
        // All directions share the stem.
        stem: 12,
      );

  @override
  bool shouldRepaint(_LanePainter old) =>
      lane != old.lane || color != old.color;
}
