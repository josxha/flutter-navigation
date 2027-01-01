import 'dart:math';

import 'package:meta/meta.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/off_route_rule.dart';
import 'package:navigation_engine/src/route.dart';

/// Another route that the user can take instead of the current one.
final class RouteAlternative {
  new _({
    required this.route,
    required this.forkDistance,
    required this.ownForkDistance,
    required this.timeDifference,
  });

  /// Compares the route [other] with the [current] one, for a user who has done
  /// [distance] meters of the current one.
  ///
  /// Returns null if both are the same, or if [other] doesn't start on the rest
  /// of the current one.
  @internal
  static RouteAlternative? compare(
    NavigationRoute current,
    NavigationRoute other, {
    double distance = 0,
  }) {
    // The line of the same road can differ a bit between two answers.
    const sameRoad = 15.0;
    const step = 20.0;
    final start = current.match(
      other.geometry.first,
      from: 0,
      to: distance + 200,
      expected: distance,
      costPerMeter: 0.01,
    );
    if (start.distanceToRoute > 50) return null;
    var fork = start.distance;
    var ownFork = 0.0;
    for (var own = 0.0; ; own += step) {
      if (own >= other.distance) return null;
      final match = current.match(
        other.positionAt(own),
        from: max(0, fork - step),
        to: fork + 3 * step,
        expected: fork + step,
        costPerMeter: 0.01,
      );
      // The start can be beside the road.
      if (match.distanceToRoute > (own == 0 ? 50 : sameRoad)) break;
      fork = match.distance;
      ownFork = own;
    }
    return RouteAlternative._(
      route: other,
      forkDistance: fork,
      ownForkDistance: ownFork,
      timeDifference: Duration(
        seconds:
            (other.duration -
                    other.durationTo(ownFork) -
                    current.duration +
                    current.durationTo(fork))
                .round(),
      ),
    );
  }

  /// The whole route.
  final NavigationRoute route;

  /// Where the route leaves the current one, in meters from the start of the
  /// current one.
  final double forkDistance;

  /// Where the route leaves the current one, in meters from its own start.
  final double ownForkDistance;

  /// How much longer the route takes. Negative if it is faster.
  final Duration timeDifference;

  /// The line of the route from the fork to the destination.
  late final List<GeoPoint> lineFromFork = [
    route.positionAt(ownForkDistance),
    ...route.geometry.skip(route.segmentAt(ownForkDistance) + 1),
  ];

  /// Whether a user at [location], who is off the current route, took this one.
  @internal
  bool isTakenAt(DeviceLocation location, OffRouteRule rule) {
    final match = route.match(
      location.position,
      from: ownForkDistance,
      to: ownForkDistance + 1000,
      expected: ownForkDistance,
      costPerMeter: 0,
      course: location.knownCourse,
    );
    return !rule.isOffRoute(
      location,
      distanceToRoute: match.distanceToRoute,
      wasOffRoute: true,
    );
  }
}
