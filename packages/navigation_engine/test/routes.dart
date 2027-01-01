import 'dart:math';

import 'package:navigation_engine/navigation_engine.dart';

/// A point [east] and [north] meters from a place in Salzburg.
GeoPoint at(double east, double north) => GeoPoint(
  lat: 47.8 + north / 111195,
  lon: 13 + east / (111195 * cos(47.8 * pi / 180)),
);

/// A route with a step for each of [lines], driven with 10 m/s.
///
/// The first point of a line is the last one of the line before. Each stop is
/// the index of a line, and the waypoint is at the end of it.
NavigationRoute routeOf(
  List<List<GeoPoint>> lines, {
  List<int> stops = const [],
  List<SegmentAnnotation> annotations = const [],
}) {
  final geometry = [lines.first.first];
  final steps = <RouteStep>[];
  for (final line in lines) {
    final start = geometry.length - 1;
    geometry.addAll(line.skip(1));
    var length = 0.0;
    for (var i = 0; i + 1 < line.length; i++) {
      length += line[i].distanceTo(line[i + 1]);
    }
    steps.add(
      RouteStep(
        startIndex: start,
        endIndex: geometry.length - 1,
        duration: length / 10,
        visualInstructions: [
          for (final distance in [length, 100.0])
            VisualInstruction(
              primary: InstructionContent(text: '${steps.length}'),
              distanceBeforeManeuver: distance,
            ),
        ],
        spokenInstructions: [
          SpokenInstruction(
            text: 'Maneuver ${steps.length}',
            distanceBeforeManeuver: 100,
          ),
        ],
      ),
    );
  }
  return NavigationRoute(
    geometry: geometry,
    steps: steps,
    annotations: annotations,
    waypoints: [
      Waypoint(position: geometry.first, index: 0),
      for (final stop in stops)
        Waypoint(
          position: lines[stop].last,
          index: steps[stop].endIndex,
        ),
      Waypoint(position: geometry.last, index: geometry.length - 1),
    ],
  );
}

final DateTime start = DateTime.utc(2027);

/// A location of a good GPS, [seconds] after the [start].
UserLocation location(
  GeoPoint position, {
  double seconds = 0,
  double accuracy = 5,
  double? course,
  double? speed,
}) => UserLocation(
  position: position,
  accuracy: accuracy,
  time: start.add(Duration(milliseconds: (seconds * 1000).round())),
  course: course,
  speed: speed,
);

/// One location every [every] meters along [route], with the error of a GPS and
/// without course and speed, next to the true distance from the start.
Iterable<(double, UserLocation)> drive(
  NavigationRoute route, {
  double every = 14,
  double error = 7,
  int seed = 1,
}) sync* {
  final random = Random(seed);
  double next() => (random.nextDouble() * 2 - 1) * error;
  for (var d = 0.0; d < route.distance; d += every) {
    final (east, north) = (next(), next());
    final position = route.positionAt(d);
    yield (
      d,
      location(
        GeoPoint(
          lat: position.lat + north / 111195,
          lon: position.lon + east / (111195 * cos(position.lat * pi / 180)),
        ),
        seconds: d / 10,
      ),
    );
  }
}
