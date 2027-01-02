import 'dart:math';

import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/play_locations.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/segment_annotation.dart';

/// A drive along [route], for demos and tests.
///
/// {@category Simulation and recording}
final class const SimulatedDrive(
  /// The route to drive.
  final NavigationRoute route, {

  /// The time between two locations.
  final Duration interval = const Duration(seconds: 1),

  /// How many times faster than the routing service expects. The speed of the
  /// locations stays the expected one, to show it as on a real drive.
  final double speedFactor = 1,

  /// How far from the start of the route the drive begins, in meters.
  final double startDistance = 0,

  /// Whether the drive keeps to the speed limits that the route has. Services
  /// can expect more, as Valhalla often does.
  final bool followsSpeedLimits = true,

  /// Where the driver leaves the route and goes straight on, in meters from
  /// its start, for example to test a new route. Null to follow the
  /// route to the end. A place before the [startDistance] changes nothing.
  final double? leavesRouteAt,

  /// How far the driver turns at [leavesRouteAt], in degrees clockwise. With 0,
  /// it is straight on.
  final double leavingTurn = 0,

  /// How many meters the driver goes on after [leavesRouteAt], where the drive
  /// ends.
  final double leavingDistance = 300,
}) {
  /// All locations of the drive. The time of the first one is [start].
  Iterable<DeviceLocation> locations({required DateTime start}) sync* {
    if (interval <= Duration.zero || !(speedFactor > 0)) {
      throw StateError('The interval and the speed factor must be positive');
    }
    final seconds = interval.inMicroseconds / Duration.microsecondsPerSecond;
    final (:distances, :times) = _createSchedule();
    final duration = times.last;
    double distanceAfter(double time) =>
        NavigationRoute.convert(time, times, distances);
    final begin = NavigationRoute.convert(startDistance, distances, times);
    final exit = _createExit(distances, times);
    for (var i = 0; ; i++) {
      final driven = begin + i * seconds * speedFactor;
      if (exit != null && driven >= exit.time) {
        final beyond = min(
          (driven - exit.time) * exit.speed,
          leavingDistance,
        );
        final isEnd = beyond >= leavingDistance;
        yield DeviceLocation(
          position: exit.position.moved(exit.course, beyond),
          accuracy: 5,
          time: start.add(interval * i),
          course: exit.course,
          speed: isEnd ? 0 : exit.speed,
        );
        if (isEnd) return;
        continue;
      }
      final isEnd = driven >= duration;
      final distance = isEnd ? route.distance : distanceAfter(driven);
      final next = distanceAfter(driven + seconds * speedFactor);
      final speed = (next - distance) / seconds / speedFactor;
      yield DeviceLocation(
        position: route.positionAt(distance),
        accuracy: 5,
        time: start.add(interval * i),
        course: route.courseAt(distance),
        speed: isEnd
            ? 0
            // The next location can be on a faster road.
            : min(speed, _limitOf(route.segmentAt(distance))),
      );
      if (isEnd) return;
    }
  }

  /// When and where the driver leaves the route, with the direction and the
  /// speed after that. Null if the driver stays on it.
  ({double time, double speed, GeoPoint position, double course})? _createExit(
    List<double> distances,
    List<double> times,
  ) {
    final at = leavesRouteAt;
    if (at == null || at < startDistance || at <= 0 || at >= route.distance) {
      return null;
    }
    double timeAt(double distance) =>
        NavigationRoute.convert(distance, distances, times);
    final before = max<double>(0, at - 10);
    final seconds = timeAt(at) - timeAt(before);
    final position = route.positionAt(at);
    return (
      time: timeAt(at),
      speed: seconds > 0 ? (at - before) / seconds : 10,
      position: position,
      course: (route.positionAt(before).courseTo(position) + leavingTurn) % 360,
    );
  }

  /// The distance and the time at each point of the route.
  ({List<double> distances, List<double> times}) _createSchedule() {
    final distances = <double>[0];
    final times = <double>[0];
    for (var i = 0; i + 1 < route.geometry.length; i++) {
      final from = route.distanceAt(i);
      final to = route.distanceAt(i + 1);
      final expected = route.durationTo(to) - route.durationTo(from);
      distances.add(to);
      times.add(times.last + max(expected, (to - from) / _limitOf(i)));
    }
    return (distances: distances, times: times);
  }

  /// The speed limit of a segment in meters per second.
  double _limitOf(int segment) =>
      switch (route.annotations.elementAtOrNull(segment)?.speedLimit) {
        final MaximumSpeed limit
            when followsSpeedLimits && limit.metersPerSecond > 0 =>
          limit.metersPerSecond,
        _ => double.infinity,
      };

  /// The [locations] in real time, one every [interval].
  Stream<DeviceLocation> play() =>
      playLocations(locations(start: DateTime.now()));
}
