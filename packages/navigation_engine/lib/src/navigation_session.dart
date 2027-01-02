import 'dart:math';

import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/off_route_rule.dart';
import 'package:navigation_engine/src/position_estimation.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/trip_state.dart';

/// Follows the user along a route.
///
/// Call [update] with each location of the device. Without a location for some
/// time, such as in a tunnel, call [estimate].
///
/// {@category Navigation}
final class NavigationSession {
  /// Starts a trip, or goes on with a saved one.
  ///
  /// [savedTrip] is the result of [toJson]. [route] has to be the same route as
  /// before.
  new(
    this._route, {
    this.offRouteRule = const OffRouteRule(),
    this.arrivalDistance = 30,
    this.maxAccuracy = 50,
    this.estimation = const .lastSpeed(),
    Map<String, Object?>? savedTrip,
  }) : _trip = switch (savedTrip) {
         null => null,
         final json => _Trip.fromJson(json, _route),
       };

  /// Decides when the user is off the route.
  final OffRouteRule offRouteRule;

  /// How close to a stop or the destination the user has to be to arrive, in
  /// meters along the route.
  final double arrivalDistance;

  /// The engine doesn't use locations that are less accurate than this, in
  /// meters, and estimates the position instead.
  final double maxAccuracy;

  /// How [estimate] moves the user without a location.
  final PositionEstimation estimation;

  NavigationRoute _route;
  _Trip? _trip;

  /// The route that the user follows.
  NavigationRoute get route => _route;

  /// The state after the last location. Null before the first one.
  TripState? get state => switch (_trip) {
    null => null,
    final trip => _stateOf(trip),
  };

  /// What to save to go on with the trip later, for example after a restart of
  /// the app. Null before the first location.
  ///
  /// It doesn't include the route, which never changes. Save the response of
  /// the routing service once for it.
  Map<String, Object?>? toJson() => _trip?.toJson();

  /// Follows another route from now on, for example after the user left the one
  /// before. The start and the traveled distance of the trip stay.
  ///
  /// Returns the state on the new route. Null before the first location.
  TripState? changeRoute(NavigationRoute route) {
    _route = route;
    final trip = _trip;
    if (trip == null) return null;
    return _stateOf(
      _trip = _start(
        trip.location,
        startedAt: trip.startedAt,
        traveled: trip.traveled,
      ),
    );
  }

  /// Moves the user to [location], and returns the new state.
  TripState update(DeviceLocation location) {
    final trip = _trip;
    if (trip == null) {
      return _stateOf(
        _trip = _start(location, startedAt: location.time, traveled: 0),
      );
    }
    if (trip.isArrived) return _stateOf(trip);
    if (location.accuracy > maxAccuracy) return estimate(location.time)!;
    return _stateOf(_trip = _move(trip, location));
  }

  /// Estimates where the user is at [time] along the route, see [estimation].
  ///
  /// Call it about once per second while there is no location. It doesn't
  /// change the session, and the next location corrects the position. The user
  /// never arrives this way.
  ///
  /// Null before the first location.
  TripState? estimate(DateTime time) {
    final trip = _trip;
    if (trip == null) return null;
    final speed = trip.location.knownSpeed ?? trip.speed;
    if (trip.isOffRoute || trip.isArrived || speed == null) {
      return _stateOf(trip);
    }
    final elapsed = time.difference(trip.location.time);
    if (elapsed <= Duration.zero) return _stateOf(trip);
    final estimated = estimation.distanceAfter(
      elapsed,
      route: _route,
      distance: trip.distance,
      speed: speed,
    );
    if (estimated == null) return _stateOf(trip);
    final distance = min(_route.distance, estimated);
    return _stateOf(
      trip.copyWith(distance: distance, step: _stepAt(distance, trip.step)),
      isEstimated: true,
    );
  }

  _Trip _start(
    DeviceLocation location, {
    required DateTime startedAt,
    required double traveled,
  }) {
    final course = _courseOf(location, null);
    final match = _avoidArrival(
      _matchFar(location, course, from: 0, to: _route.distance, expected: 0),
      near: () => _matchNear(location, course, distance: 0, moved: 0),
      isOff: (match) => offRouteRule.isOffRoute(
        location,
        distanceToRoute: match.distanceToRoute,
        wasOffRoute: false,
      ),
    );
    return _finish(
      _Trip(
        location: location,
        distance: match.distance,
        distanceToRoute: match.distanceToRoute,
        isOffRoute: offRouteRule.isOffRoute(
          location,
          distanceToRoute: match.distanceToRoute,
          wasOffRoute: false,
        ),
        isArrived: false,
        step: 0,
        // The user is already at the first one.
        nextWaypoint: min(1, _route.waypoints.length),
        startedAt: startedAt,
        traveled: traveled,
        speed: null,
      ),
    );
  }

  /// A place far from the last one has to fit clearly better. At most, this
  /// costs less than the opposite direction, so that the way back of a route is
  /// found too.
  static const double _farCost = 0.05;
  static const double _maxFarCost = 25;

  /// How far back the user can go between two locations. Also how far the user
  /// has to go back to return to the step before, so that the instructions
  /// don't change back and forth at a maneuver.
  static const double _backwards = 30;

  /// A place around [distance], after the user [moved] some meters.
  RouteMatch _matchNear(
    DeviceLocation location,
    double? course, {
    required double distance,
    required double moved,
  }) => _route.match(
    location.position,
    from: max(0, distance - _backwards),
    // The way can be longer than the straight line.
    to: distance + moved * 1.5 + 50,
    expected: distance + moved,
    costPerMeter: 0.2,
    course: course,
  );

  /// A place on a longer part of the route.
  RouteMatch _matchFar(
    DeviceLocation location,
    double? course, {
    required double from,
    required double to,
    required double expected,
  }) => _route.match(
    location.position,
    from: from,
    to: to,
    expected: expected,
    costPerMeter: _farCost,
    maxCost: _maxFarCost,
    course: course,
  );

  /// Prefers a place [near] the last one to an arrival. Otherwise, a round trip
  /// could be over at the start, where the destination is too.
  RouteMatch _avoidArrival(
    RouteMatch match, {
    required RouteMatch Function() near,
    required bool Function(RouteMatch match) isOff,
  }) {
    if (match.distance < _route.distance - arrivalDistance) return match;
    final other = near();
    return isOff(other) ? match : other;
  }

  _Trip _move(_Trip trip, DeviceLocation location) {
    final moved = trip.location.position.distanceTo(location.position);
    final course = _courseOf(location, trip);
    // Coming back to the route in the wrong direction is no way back along it.
    double turnedAt(RouteMatch match) =>
        trip.turnedAt ?? (trip.isOffRoute ? match.distance : trip.distance);
    bool isWrongWay(RouteMatch match) => switch (offRouteRule.maxWrongWay) {
      null => false,
      // The user stands.
      _ when course == null => trip.isWrongWay,
      final max =>
        turnedAt(match) - match.distance >= max && _isOpposite(match, course),
    };
    bool isFar(RouteMatch match) => offRouteRule.isOffRoute(
      location,
      distanceToRoute: match.distanceToRoute,
      wasOffRoute: trip.isOffRoute,
    );
    bool isOff(RouteMatch match) => isFar(match) || isWrongWay(match);
    RouteMatch near() => _matchNear(
      location,
      course,
      distance: trip.distance,
      moved: moved,
    );
    RouteMatch far({required double from, required double to}) => _matchFar(
      location,
      course,
      from: from,
      to: to,
      expected: trip.distance,
    );

    var match = trip.isOffRoute ? null : near();
    if (match == null || isOff(match)) {
      // Not near the last place. Then ahead, for example after a shortcut, but
      // not past a stop that the user has not visited.
      final back = max<double>(0, trip.distance - _backwards);
      final ahead = _avoidArrival(
        far(from: back, to: _nextStop(trip.nextWaypoint)),
        near: near,
        isOff: isOff,
      );
      if (match == null ||
          !isOff(ahead) ||
          ahead.distanceToRoute < match.distanceToRoute) {
        match = ahead;
      }
      // Last, on the part that the user already passed.
      if (isOff(match)) {
        final behind = far(from: 0, to: back);
        if (!isOff(behind)) match = behind;
      }
    }
    final isOffRoute = isOff(match);
    final distance = isOffRoute ? trip.distance : match.distance;
    final seconds =
        location.time.difference(trip.location.time).inMicroseconds /
        Duration.microsecondsPerSecond;
    return _finish(
      _Trip(
        location: location,
        distance: distance,
        distanceToRoute: match.distanceToRoute,
        isOffRoute: isOffRoute,
        isArrived: false,
        step: trip.step,
        nextWaypoint: trip.nextWaypoint,
        startedAt: trip.startedAt,
        traveled: trip.traveled + moved,
        speed: seconds > 0 ? moved / seconds : trip.speed,
        turnedAt: course == null
            ? trip.turnedAt
            : _isOpposite(match, course) && (!isFar(match) || isWrongWay(match))
            ? turnedAt(match)
            : null,
        isWrongWay: isWrongWay(match),
      ),
    );
  }

  /// Whether [course] is against the direction of the route at [match].
  bool _isOpposite(RouteMatch match, double course) {
    final turn = (course - _route.courseAt(match.distance) + 540) % 360 - 180;
    return turn.abs() > 120;
  }

  /// The direction of travel, which is unknown while the user hardly moves.
  double? _courseOf(DeviceLocation location, _Trip? trip) {
    final course = location.knownCourse;
    if (course != null && (location.knownSpeed ?? 0) > 2) return course;
    final last = trip?.location.position;
    if (last == null || last.distanceTo(location.position) < 5) return null;
    return last.courseTo(location.position);
  }

  /// The distance to the next stop that the user has not visited.
  double _nextStop(int nextWaypoint) {
    for (final waypoint in _route.waypoints.skip(nextWaypoint)) {
      if (waypoint.isStop) return _route.distanceAt(waypoint.index);
    }
    return _route.distance;
  }

  /// Updates the step and the waypoints to the distance of [trip].
  _Trip _finish(_Trip trip) {
    if (trip.isOffRoute) return trip;
    if (trip.distance >= _route.distance - arrivalDistance) {
      return trip.copyWith(
        step: _route.steps.length - 1,
        nextWaypoint: _route.waypoints.length,
        isArrived: true,
      );
    }
    var next = trip.nextWaypoint;
    while (next < _route.waypoints.length - 1 &&
        _route.distanceAt(_route.waypoints[next].index) <=
            trip.distance + arrivalDistance) {
      next++;
    }
    return trip.copyWith(
      step: _stepAt(trip.distance, trip.step),
      nextWaypoint: next,
    );
  }

  /// The step at [distance], if the one before was [last].
  int _stepAt(double distance, int last) {
    final steps = _route.steps;
    // Half a meter, as a location at the maneuver counts as the next step.
    var step = steps.indexWhere(
      (step) => _route.distanceAt(step.endIndex) > distance + 0.5,
    );
    if (step < 0) step = steps.length - 1;
    return step < last &&
            distance > _route.distanceAt(steps[last].startIndex) - _backwards
        ? last
        : step;
  }

  TripState _stateOf(_Trip trip, {bool isEstimated = false}) => TripState(
    route: _route,
    status: trip.isArrived
        ? .arrived
        : trip.isOffRoute
        ? .offRoute
        : .onRoute,
    location: trip.location,
    position: trip.isOffRoute
        ? trip.location.position
        : _route.positionAt(trip.distance),
    course: trip.isOffRoute
        ? trip.location.knownCourse
        : _route.courseAt(trip.distance),
    isEstimated: isEstimated,
    distanceToRoute: trip.distanceToRoute,
    distanceOnRoute: trip.distance,
    stepIndex: trip.step,
    nextWaypointIndex: trip.nextWaypoint,
    startedAt: trip.startedAt,
    distanceTraveled: trip.traveled,
    isWrongWay: trip.isWrongWay,
  );
}

/// What the session knows. Everything else follows from it and the route.
final class const _Trip({
  required final DeviceLocation location,
  required final double distance,
  required final double distanceToRoute,
  required final bool isOffRoute,
  required final bool isArrived,
  required final int step,
  required final int nextWaypoint,
  required final DateTime startedAt,
  required final double traveled,

  /// The speed between the last two locations, for devices that report none.
  required final double? speed,

  /// The distance along the route where the user started to go in the wrong
  /// direction. Null if the direction is right.
  final double? turnedAt,

  /// Whether the user has gone too far in the wrong direction.
  final bool isWrongWay = false,
}) {
  factory fromJson(Map<String, Object?> json, NavigationRoute route) {
    final trip = _Trip(
      location: .fromJson(json['location']! as Map<String, Object?>),
      distance: (json['distance']! as num).toDouble(),
      distanceToRoute: (json['distanceToRoute']! as num).toDouble(),
      isOffRoute: json['isOffRoute']! as bool,
      isArrived: json['isArrived']! as bool,
      step: (json['step']! as num).toInt(),
      nextWaypoint: (json['nextWaypoint']! as num).toInt(),
      startedAt: .parse(json['startedAt']! as String),
      traveled: (json['traveled']! as num).toDouble(),
      speed: (json['speed'] as num?)?.toDouble(),
      turnedAt: (json['turnedAt'] as num?)?.toDouble(),
      isWrongWay: json['isWrongWay'] == true,
    );
    if (trip.distance > route.distance + 1 ||
        trip.step >= route.steps.length ||
        trip.nextWaypoint > route.waypoints.length) {
      throw const FormatException('The saved trip is on another route');
    }
    return trip;
  }

  Map<String, Object?> toJson() => {
    'location': location.toJson(),
    'distance': distance,
    'distanceToRoute': distanceToRoute,
    'isOffRoute': isOffRoute,
    'isArrived': isArrived,
    'step': step,
    'nextWaypoint': nextWaypoint,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'traveled': traveled,
    'speed': ?speed,
    'turnedAt': ?turnedAt,
    'isWrongWay': isWrongWay,
  };

  _Trip copyWith({
    double? distance,
    int? step,
    int? nextWaypoint,
    bool? isArrived,
  }) => _Trip(
    location: location,
    distance: distance ?? this.distance,
    distanceToRoute: distanceToRoute,
    isOffRoute: isOffRoute,
    isArrived: isArrived ?? this.isArrived,
    step: step ?? this.step,
    nextWaypoint: nextWaypoint ?? this.nextWaypoint,
    startedAt: startedAt,
    traveled: traveled,
    speed: speed,
    turnedAt: turnedAt,
    isWrongWay: isWrongWay,
  );
}
