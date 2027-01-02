import 'dart:math';

import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/off_route_rule.dart';
import 'package:navigation_engine/src/position_estimation.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_section.dart';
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

  /// Goes on with other data along the same route, such as new traffic. Create
  /// it with [NavigationRoute.copyWith].
  ///
  /// Throws an [ArgumentError] if the line of [route] is another one.
  void updateRoute(NavigationRoute route) {
    if (!route.hasLineOf(_route) || route.steps.length != _route.steps.length) {
      throw ArgumentError.value(route, 'route', 'is not the same route');
    }
    _route = route;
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
    if (location.accuracy > maxAccuracy) {
      return _estimateAfter(location.time.difference(trip.location.time), trip);
    }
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
    final elapsed = time.difference(trip.location.time);
    return trip.isArrived || elapsed <= Duration.zero
        ? _stateOf(trip)
        : _estimateAfter(elapsed, trip);
  }

  TripState _estimateAfter(Duration elapsed, _Trip trip) {
    final speed = trip.location.knownSpeed ?? trip.speed;
    double? estimate({bool isEndless = false}) =>
        trip.isOffRoute || speed == null || elapsed <= Duration.zero
        ? null
        : estimation.distanceAfter(
            elapsed,
            route: _route,
            distance: trip.distance,
            speed: speed,
            isEndless: isEndless,
          );
    var estimated = estimate();
    if (estimated == null) return _stateOf(trip, isEstimated: true);
    // A missing signal is normal there, so the limit doesn't count.
    if (_route.stretchAt(estimated, .tunnel) case (start: _, :final end)) {
      estimated = min(end, estimate(isEndless: true)!);
    }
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
    final course = location.courseFrom(null);
    final match = _avoidArrival(
      _matchFar(location, course, from: 0, to: _route.distance, expected: 0),
      near: () => _matchNear(
        location,
        course,
        distance: 0,
        moved: 0,
        isBack: false,
      ),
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
        place: match.distance,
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
        course: course,
        courseFrom: location.position,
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

  /// A place around [distance], after the user [moved] some meters, or went
  /// them back along the route if [isBack].
  RouteMatch _matchNear(
    DeviceLocation location,
    double? course, {
    required double distance,
    required double moved,
    required bool isBack,
  }) => _route.match(
    location.position,
    from: max(0, distance - _backwards - (isBack ? moved * 1.5 : 0)),
    // The way can be longer than the straight line.
    to: distance + moved * 1.5 + 50,
    expected: isBack ? distance - moved : distance + moved,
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
    final course = location.courseFrom(trip.courseFrom);
    bool isFar(RouteMatch match) => offRouteRule.isOffRoute(
      location,
      distanceToRoute: match.distanceToRoute,
      wasOffRoute: trip.isOffRoute && !trip.direction.isWrongWay,
    );
    _Direction directionAt(RouteMatch match) {
      // Coming back to the route in the wrong direction is no way back along
      // it, so that starts here.
      final start = trip.isOffRoute ? match.distance : trip.distance;
      return trip.direction.next(
        location,
        rule: offRouteRule,
        turn: course == null
            ? null
            : _turnBetween(_route.courseAt(match.distance), course),
        distance: match.distance,
        start: start,
        isFar: isFar(match),
      );
    }

    bool isOff(RouteMatch match) =>
        isFar(match) || directionAt(match).isWrongWay;
    final isBack = trip.direction.turnedAt != null;
    RouteMatch near() => _matchNear(
      location,
      course,
      distance: trip.place,
      moved: moved,
      isBack: isBack,
    );
    RouteMatch far({required double from, required double to}) => _matchFar(
      location,
      course,
      from: from,
      to: to,
      expected: trip.place,
    );

    final wasFar = trip.isOffRoute && !trip.direction.isWrongWay;
    var match = wasFar ? null : near();
    if (match == null || isOff(match)) {
      // Not near the last place. Then ahead, for example after a shortcut, but
      // not past a stop that the user has not visited.
      final back = max<double>(0, trip.place - _backwards);
      final ahead = _avoidArrival(
        far(from: back, to: _nextStop(trip.nextWaypoint)),
        near: near,
        isOff: isOff,
      );
      if (match == null ||
          !isOff(ahead) ||
          (isFar(match) && ahead.distanceToRoute < match.distanceToRoute)) {
        match = ahead;
      }
      // Last, on the part that the user already passed, but not before a stop
      // that they visited. In the wrong direction on the route, they are not
      // there: the way out can be on the same road as the way back.
      if (isFar(match)) {
        final behind = far(
          from: min(back, _lastStop(trip.nextWaypoint)),
          to: back,
        );
        if (!isOff(behind)) match = behind;
      }
    }
    final isOffRoute = isOff(match);
    final seconds =
        location.time.difference(trip.location.time).inMicroseconds /
        Duration.microsecondsPerSecond;
    return _finish(
      _Trip(
        location: location,
        distance: isOffRoute ? trip.distance : match.distance,
        place: isFar(match) ? trip.distance : match.distance,
        distanceToRoute: match.distanceToRoute,
        isOffRoute: isOffRoute,
        isArrived: false,
        step: trip.step,
        nextWaypoint: trip.nextWaypoint,
        startedAt: trip.startedAt,
        traveled: trip.traveled + moved,
        speed: seconds > 0 ? moved / seconds : trip.speed,
        course: course ?? trip.course,
        courseFrom: course == null ? trip.courseFrom : location.position,
        direction: directionAt(match),
      ),
    );
  }

  /// The turn from one direction to another, from 0 to 180 degrees.
  static double _turnBetween(double a, double b) =>
      ((b - a + 540) % 360 - 180).abs();

  /// The distance to the last stop that the user visited, or to the start.
  double _lastStop(int nextWaypoint) {
    for (final waypoint
        in _route.waypoints.take(nextWaypoint).toList().reversed) {
      if (waypoint.isStop) return _route.distanceAt(waypoint.index);
    }
    return 0;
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
    course: trip.isOffRoute ? trip.course : _route.courseAt(trip.distance),
    isEstimated: isEstimated,
    distanceToRoute: trip.distanceToRoute,
    distanceOnRoute: trip.distance,
    stepIndex: trip.step,
    nextWaypointIndex: trip.nextWaypoint,
    startedAt: trip.startedAt,
    distanceTraveled: trip.traveled,
    isWrongWay: trip.direction.isWrongWay,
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

  /// The place of the user along the route. Unlike [distance], it also moves in
  /// the wrong direction.
  required final double place,

  /// The last known direction of travel, and where to measure the next one
  /// from.
  required final double? course,
  required final GeoPoint courseFrom,
  final _Direction direction = const _Direction(),
}) {
  factory fromJson(Map<String, Object?> json, NavigationRoute route) {
    final location = DeviceLocation.fromJson(
      json['location']! as Map<String, Object?>,
    );
    final distance = (json['distance']! as num).toDouble();
    final trip = _Trip(
      location: location,
      distance: distance,
      place: (json['place'] as num?)?.toDouble() ?? distance,
      distanceToRoute: (json['distanceToRoute']! as num).toDouble(),
      isOffRoute: json['isOffRoute']! as bool,
      isArrived: json['isArrived']! as bool,
      step: (json['step']! as num).toInt(),
      nextWaypoint: (json['nextWaypoint']! as num).toInt(),
      startedAt: .parse(json['startedAt']! as String),
      traveled: (json['traveled']! as num).toDouble(),
      speed: (json['speed'] as num?)?.toDouble(),
      course: (json['course'] as num?)?.toDouble(),
      courseFrom: location.position,
      direction: _Direction(
        turnedAt: (json['turnedAt'] as num?)?.toDouble(),
        isWrongWay: json['isWrongWay'] == true,
      ),
    );
    if (trip.distance > route.distance + 1 ||
        trip.place > route.distance + 1 ||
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
    'place': place,
    'course': ?course,
    'turnedAt': ?direction.turnedAt,
    'isWrongWay': direction.isWrongWay,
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
    place: place,
    course: course,
    courseFrom: courseFrom,
    direction: direction,
  );
}

/// Whether the user goes along the route in the right direction.
final class const _Direction({
  /// The distance along the route where the user turned. Null if the direction
  /// is right.
  final double? turnedAt,

  /// Whether the user has gone too far in the wrong direction.
  final bool isWrongWay = false,
}) {
  /// The direction at [location], which is [distance] meters along the route.
  ///
  /// [turn] is the angle between the travel and the route, or null if the user
  /// hardly moves. A user who turned did it at [start]. Away from the route,
  /// [isFar], there is no wrong direction.
  _Direction next(
    DeviceLocation location, {
    required OffRouteRule rule,
    required double? turn,
    required double distance,
    required double start,
    required bool isFar,
  }) {
    if (turn == null || location.accuracy > rule.minAccuracy) return this;
    if (isFar || turn < 60) return const _Direction();
    // Around a corner, the user goes across the route for a moment.
    if (turn < 120) return this;
    final turnedAt = this.turnedAt ?? start;
    return _Direction(
      turnedAt: turnedAt,
      isWrongWay: rule.isWrongWay(
        location,
        distanceBack: turnedAt - distance,
        wasWrongWay: isWrongWay,
      ),
    );
  }
}
