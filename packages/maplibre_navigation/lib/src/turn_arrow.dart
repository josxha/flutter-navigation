import 'dart:math';

import 'package:navigation_engine/navigation_engine.dart';

/// How much of the road before and after the maneuver the arrow covers, in
/// meters.
const _length = 30.0;

/// The length of each side of the head in meters.
const _headLength = 9.0;

/// The lines of an arrow along [route] at the end of the step [stepIndex]: the
/// shaft, and the head. Empty if the route ends there.
List<List<GeoPoint>> createTurnArrow(NavigationRoute route, int stepIndex) {
  final step = route.steps[stepIndex];
  var next = route.steps.elementAtOrNull(stepIndex + 1);
  // To the exit of a roundabout instead of somewhere in it.
  if (next?.maneuverType case .roundabout || .rotary || .roundaboutTurn) {
    final exit = route.steps.elementAtOrNull(stepIndex + 2);
    if (exit?.maneuverType case .exitRoundabout || .exitRotary) next = exit;
  }
  if (next == null || next.startIndex == next.endIndex) return const [];

  final from = max(
    route.distanceAt(step.startIndex),
    route.distanceAt(step.endIndex) - _length,
  );
  final to = min(
    route.distanceAt(next.endIndex),
    route.distanceAt(next.startIndex) + _length,
  );
  final tip = route.positionAt(to);
  final back = route.positionAt(to - 5).courseTo(tip) + 180;
  return [
    [
      route.positionAt(from),
      for (var i = route.segmentAt(from) + 1; route.distanceAt(i) < to; i++)
        route.geometry[i],
      tip,
    ],
    [_move(tip, back - 40), tip, _move(tip, back + 40)],
  ];
}

/// The point that is [_headLength] away from [point] in the direction [course].
GeoPoint _move(GeoPoint point, double course) {
  const degreesPerMeter = 1 / 111195;
  final radians = course * pi / 180;
  return GeoPoint(
    lat: point.lat + cos(radians) * _headLength * degreesPerMeter,
    lon:
        point.lon +
        sin(radians) *
            _headLength *
            degreesPerMeter /
            cos(point.lat * pi / 180),
  );
}
