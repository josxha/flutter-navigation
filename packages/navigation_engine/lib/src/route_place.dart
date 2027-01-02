import 'dart:math';

import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/route.dart';

/// Finds the part of [route] that goes along [line] in the same direction, in
/// meters from the start of the route. Null if there is none.
///
/// The line is from another map, so it can be some meters beside the route. The
/// route can join it or leave it on the way.
({double start, double end})? findPartAlong(
  NavigationRoute route,
  List<GeoPoint> line,
) {
  // The other direction of a wide road is about 20 m away, but a line can also
  // be as wrong.
  const maxDistance = 30.0;
  const step = 100.0;
  final distances = [0.0];
  for (var i = 0; i + 1 < line.length; i++) {
    distances.add(distances.last + line[i].distanceTo(line[i + 1]));
  }
  final length = distances.last;
  if (length < 1) {
    // A place without a direction has to be closer.
    final distance = route.distanceOf(line.first, maxDistance: 10);
    return distance == null ? null : (start: distance, end: distance);
  }

  (GeoPoint, double) pointAt(double distance) {
    var i = 0;
    while (i + 2 < line.length && distances[i + 1] <= distance) {
      i++;
    }
    final part = distances[i + 1] - distances[i];
    final t = part == 0 ? 0.0 : (distance - distances[i]) / part;
    final (from, to) = (line[i], line[i + 1]);
    return (
      GeoPoint(
        lat: from.lat + (to.lat - from.lat) * t,
        lon: from.lon + (to.lon - from.lon) * t,
      ),
      from.courseTo(to),
    );
  }

  double? match(double distance, {double from = 0, double? to}) {
    final (position, course) = pointAt(distance);
    final place = route.match(
      position,
      from: from,
      to: min(to ?? route.distance, route.distance),
      expected: from,
      costPerMeter: 0,
      course: course,
    );
    if (place.distanceToRoute > maxDistance) return null;
    final turn = (route.courseAt(place.distance) - course + 540) % 360 - 180;
    return turn.abs() > 60 ? null : place.distance;
  }

  // Most lines are nowhere near, so look at a few points first.
  if (![for (var i = 0; i <= 4; i++) i / 4].any(
    (part) => match(length * part) != null,
  )) {
    return null;
  }
  final parts = (length / step).ceil().clamp(4, 200);
  double? start;
  double? end;
  for (var i = 0; i <= parts; i++) {
    final place = match(
      length * i / parts,
      from: end ?? 0,
      // Not to a part of the route that comes back later.
      to: end == null ? null : end + 2 * length / parts + step,
    );
    if (place == null) {
      if (start != null) break;
      continue;
    }
    start ??= place;
    end = place;
  }
  if (start == null || end == null) return null;
  // A route that only crosses the line, or leaves the road before it.
  return end - start < min(step, length / 2) ? null : (start: start, end: end);
}
