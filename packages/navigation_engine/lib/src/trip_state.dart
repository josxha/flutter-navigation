import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/segment_annotation.dart';

/// Whether the user follows the route.
///
/// {@category Navigation}
enum TripStatus {
  /// The user is on the route.
  onRoute,

  /// The user left the route. This is the time to request a new one.
  offRoute,

  /// The user reached the destination.
  arrived,
}

/// Where the user is on the trip.
///
/// {@category Navigation}
final class const TripState({
  /// The route that the user follows.
  required final NavigationRoute route,

  /// Whether the user follows the route.
  required final TripStatus status,

  /// The last location of the device that was accurate enough.
  required final DeviceLocation location,

  /// Where to show the user: on the route, or at the reported location if the
  /// user is off the route.
  required final GeoPoint position,

  /// The direction to show in degrees, clockwise from north: the one of the
  /// road, or the reported one if the user is off the route.
  required final double? course,

  /// Whether there is no current location that is accurate enough, so that
  /// [position] is only estimated or old.
  required final bool isEstimated,

  /// How far the user is from the route in meters.
  required final double distanceToRoute,

  /// How far along the route the user is, in meters from its start.
  ///
  /// It doesn't change while the user is off the route. The values that depend
  /// on it, such as [durationRemaining], don't either.
  required final double distanceOnRoute,

  /// The index of the current step in [NavigationRoute.steps].
  required final int stepIndex,

  /// The index in [NavigationRoute.waypoints] of the next waypoint to visit.
  /// After the arrival, it is the number of waypoints.
  required final int nextWaypointIndex,

  /// When the trip started.
  required final DateTime startedAt,

  /// The distance between the reported locations of the trip in meters.
  required final double distanceTraveled,

  /// Whether the user is off the route because they go along it in the wrong
  /// direction.
  final bool isWrongWay = false,
}) {
  /// The current step.
  RouteStep get step => route.steps[stepIndex];

  /// The step after the current one, which starts with the next maneuver.
  RouteStep? get nextStep => route.steps.elementAtOrNull(stepIndex + 1);

  /// The waypoints that are left. Use them to request a new route.
  List<Waypoint> get remainingWaypoints =>
      route.waypoints.sublist(nextWaypointIndex);

  /// The distance to the next maneuver in meters.
  double get distanceToManeuver =>
      _positive(route.distanceAt(step.endIndex) - distanceOnRoute);

  /// The time to the next maneuver in seconds.
  double get durationToManeuver => _positive(
    route.durationTo(route.distanceAt(step.endIndex)) -
        route.durationTo(distanceOnRoute),
  );

  /// The distance to the destination in meters.
  double get distanceRemaining => _positive(route.distance - distanceOnRoute);

  /// The time to the destination in seconds.
  double get durationRemaining =>
      _positive(route.duration - route.durationTo(distanceOnRoute));

  static double _positive(double value) => value < 0 ? 0 : value;

  /// What the routing service says about the road here, such as the speed
  /// limit.
  SegmentAnnotation? get annotation => status == .offRoute
      ? null
      : route.annotations.elementAtOrNull(route.segmentAt(distanceOnRoute));

  /// What to show now.
  VisualInstruction? get visualInstruction => status == .onRoute
      ? step.visualInstructions
            .where((e) => _isReached(e.distanceBeforeManeuver))
            .lastOrNull
      : null;

  /// What to say now.
  ///
  /// It is the same object until the next instruction. Say it only if it is
  /// not [identical] to the one before. After the arrival, it is the last one
  /// of the route, as the trip can end before its distance is reached.
  SpokenInstruction? get spokenInstruction => switch (status) {
    .onRoute =>
      step.spokenInstructions
          .where((e) => _isReached(e.distanceBeforeManeuver))
          .lastOrNull,
    .offRoute => null,
    .arrived =>
      route.steps
          .where((step) => step.endIndex == route.geometry.length - 1)
          .expand((step) => step.spokenInstructions)
          .lastOrNull,
  };

  /// A bit early, as services measure the distances differently. Otherwise, the
  /// first instruction of a step could be missing at its start.
  bool _isReached(double distanceBeforeManeuver) =>
      distanceToManeuver <= distanceBeforeManeuver + 5;
}
