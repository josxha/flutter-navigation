import 'dart:math';

import 'package:meta/meta.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/off_route_rule.dart';
import 'package:navigation_engine/src/route.dart';

/// Another route that the user can take instead of the current one.
///
/// {@category Routes}
final class RouteAlternative {
  new _({
    required this.route,
    required this.forkDistance,
    required this.ownForkDistance,
    required this.separateDistance,
    required this.timeDifference,
  });

  /// The routes [others] compared with the [current] one, from the start. Those
  /// that are the same are left out.
  ///
  /// During a trip, `NavigationController.alternatives` has them.
  static List<RouteAlternative> of(
    NavigationRoute current,
    List<NavigationRoute> others,
  ) => compareAll(current, others).alternatives;

  /// Compares the routes [others] with the [current] one, for a user who has
  /// done [distance] meters of the current one.
  ///
  /// Leaves out those that are the same, or that don't pass the place of the
  /// user. If one is the same, it is the `latest` version of the current route.
  /// Its time counts then, as the traffic can be different by now.
  @internal
  static ({List<RouteAlternative> alternatives, NavigationRoute? latest})
  compareAll(
    NavigationRoute current,
    List<NavigationRoute> others, {
    double distance = 0,
  }) {
    final forks = <(NavigationRoute, _Fork)>[];
    NavigationRoute? latest;
    for (final other in others) {
      switch (_findFork(current, other, distance: distance)) {
        case null:
          break;
        case _Fork(isSame: true):
          latest ??= other;
        case final fork:
          forks.add((other, fork));
      }
    }
    return (
      latest: latest,
      alternatives: [
        for (final (route, fork) in forks)
          RouteAlternative._(
            route: route,
            forkDistance: fork.distance,
            ownForkDistance: fork.ownDistance,
            separateDistance: [
              fork.ownDistance,
              for (final (other, _) in forks)
                if (other != route)
                  ?switch (_findFork(other, route)) {
                    _Fork(isSame: false, :final ownDistance) => ownDistance,
                    _ => null,
                  },
            ].reduce(max),
            timeDifference: _compareTimes(
              latest ?? current,
              route,
              switch (latest) {
                final latest? => _findFork(latest, route) ?? fork,
                null => fork,
              },
            ),
          ),
      ],
    );
  }

  static Duration _compareTimes(
    NavigationRoute current,
    NavigationRoute other,
    _Fork fork,
  ) => Duration(
    seconds:
        (other.duration -
                other.durationTo(fork.ownDistance) -
                current.duration +
                current.durationTo(fork.distance))
            .round(),
  );

  /// Finds where [other] leaves the [current] route, from the place on that is
  /// [distance] meters from the start of the current one. Returns null if
  /// [other] doesn't pass this place.
  static _Fork? _findFork(
    NavigationRoute current,
    NavigationRoute other, {
    double distance = 0,
  }) {
    // The line of the same road can differ a bit between two answers.
    const sameRoad = 15.0;
    const step = 20.0;
    final start = findPlace(current, other, distance: distance);
    if (start.distanceToRoute > 50) return null;
    var fork = distance;
    var ownFork = start.distance;
    for (var own = start.distance; own < other.distance; own += step) {
      final match = current.match(
        other.positionAt(own),
        from: max(0, fork - step),
        to: fork + 3 * step,
        expected: fork + step,
        costPerMeter: 0.01,
      );
      // The start can be beside the road.
      if (match.distanceToRoute > (own == start.distance ? 50 : sameRoad)) {
        return _Fork(distance: fork, ownDistance: ownFork, isSame: false);
      }
      fork = match.distance;
      ownFork = own;
    }
    return _Fork(distance: fork, ownDistance: ownFork, isSame: true);
  }

  /// The place on [other] that is [distance] meters from the start of
  /// [current].
  @internal
  static RouteMatch findPlace(
    NavigationRoute current,
    NavigationRoute other, {
    required double distance,
  }) => other.match(
    current.positionAt(distance),
    from: 0,
    to: other.distance,
    // The first time, if the route passes this place twice.
    expected: 0,
    costPerMeter: 0.0001,
    course: current.courseAt(distance),
  );

  /// The whole route.
  final NavigationRoute route;

  /// Where the route leaves the current one, in meters from the start of the
  /// current one.
  final double forkDistance;

  /// Where the route leaves the current one, in meters from its own start.
  final double ownForkDistance;

  /// Where the route has also left the other alternatives, in meters from its
  /// own start. It is the [ownForkDistance] if they share no more roads.
  final double separateDistance;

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

/// Where a route leaves another one.
final class const _Fork({
  /// The distance from the start of the other route in meters.
  required final double distance,

  /// The distance from its own start in meters.
  required final double ownDistance,

  /// Whether it never leaves the other route.
  required final bool isSame,
});
