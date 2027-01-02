/// @docImport 'package:navigation_engine/src/routing/routing_service.dart';
/// @docImport 'package:navigation_engine/src/routing/traffic_control_service.dart';
/// @docImport 'package:navigation_engine/src/routing/traffic_service.dart';
library;

import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/gps_signal.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/latest_request.dart';
import 'package:navigation_engine/src/navigation_event.dart';
import 'package:navigation_engine/src/navigation_session.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_alert.dart';
import 'package:navigation_engine/src/route_alternative.dart';
import 'package:navigation_engine/src/route_section.dart';
import 'package:navigation_engine/src/route_update.dart';
import 'package:navigation_engine/src/traffic_control.dart';
import 'package:navigation_engine/src/trip_state.dart';

/// Requests routes from the location [from] over the [waypoints] that are left,
/// with the one to follow first and alternatives after it. Returns an empty
/// list if there is none.
///
/// {@category Navigation}
typedef RouteRequest = Future<List<NavigationRoute>> Function(
  DeviceLocation from,
  List<RoutePoint> waypoints,
);

/// Finds what to tell the user about ahead on [route], in any order.
///
/// {@category Navigation}
typedef AlertFinder = List<RouteAlert> Function(NavigationRoute route);

/// Adds the current traffic to [route], and returns it with
/// [NavigationRoute.copyWith].
///
/// {@category Navigation}
typedef TrafficRequest = Future<NavigationRoute> Function(
  NavigationRoute route,
);

/// Requests the traffic lights and signs along [route], in any order.
///
/// {@category Navigation}
typedef TrafficControlRequest = Future<List<TrafficControl>> Function(
  NavigationRoute route,
);

/// What happened to [NavigationController.changeWaypoints].
///
/// {@category Navigation}
enum WaypointsChange {
  /// The user is on a route over the new waypoints.
  changed,

  /// There is no such route, so the user stays on the one before.
  noRoute,

  /// The trip ended, or it got another route meanwhile.
  canceled,
}

/// Navigates with the locations of the device.
///
/// It notifies its listeners whenever the trip changes, estimates the position
/// while there is no location, and requests a new route when the user leaves
/// the current one.
///
/// {@category Navigation}
class NavigationController extends ChangeNotifier {
  /// Creates a controller. Call [start] to navigate.
  new({
    this.requestRoute,
    this.onSpokenInstruction,
    this.onEvent,
    this.onError,
    this.rerouteInterval = const Duration(seconds: 10),
    this.maxRerouteInterval = const Duration(minutes: 1),
    this.rerouteDistance = 50,
    this.rerouteTimeout = const Duration(seconds: 30),
    this.alternativesInterval,
    this.followsAlternatives = true,
    this.updatesTraffic = true,
    this.requestTraffic,
    this.trafficInterval = const Duration(minutes: 5),
    this.requestTrafficControls,
    this.findAlerts = RouteAlert.of,
    this.alertDistance = 1000,
    this.estimateAfter = const Duration(seconds: 3),
    this.gpsTimeout = const Duration(seconds: 10),
    this.expectsTunnels = true,
  });

  /// Requests a new route while the user is off the current one, such as
  /// [RoutingService.reroute]. Without it, the controller keeps the route.
  ///
  /// With [alternativesInterval], it is also called on the route.
  final RouteRequest? requestRoute;

  /// Called once for each instruction to speak, unless [isMuted].
  final ValueChanged<SpokenInstruction>? onSpokenInstruction;

  /// Called when something happened, such as a reached stop. The state of the
  /// controller is already the new one.
  final ValueChanged<NavigationEvent>? onEvent;

  /// Called with errors of the locations and of [requestRoute]. The navigation
  /// goes on. By default, Flutter reports them.
  final void Function(Object error, StackTrace stackTrace)? onError;

  /// How long to wait between two calls of [requestRoute].
  final Duration rerouteInterval;

  /// The longest wait after errors of [requestRoute]. The second error in a
  /// row doubles the [rerouteInterval], and so does each further one, to spare
  /// a server with problems. With [Duration.zero], it never gets longer.
  ///
  /// A missing connection counts as an error too. Call [retryReroute] when it
  /// is back.
  final Duration maxRerouteInterval;

  /// How many meters the user has to move between two calls of [requestRoute],
  /// as the answer would be the same. After an error, the next call only waits
  /// for the time.
  final double rerouteDistance;

  /// How long to wait for [requestRoute], which may never complete without a
  /// connection. [onError] gets a [TimeoutException] then.
  final Duration rerouteTimeout;

  /// How often to ask [requestRoute] for other routes during the trip, for
  /// example because the traffic changes. Null to not ask. The current route
  /// stays until the user takes another one.
  final Duration? alternativesInterval;

  /// Whether to change to one of the [alternatives] when the user drives along
  /// it. Otherwise, the user is off the route there, and the controller
  /// requests a new one.
  final bool followsAlternatives;

  /// Whether the route gets the times, the traffic and the incidents of a newer
  /// answer, if [requestRoute] returns it again with traffic after the
  /// [alternativesInterval].
  ///
  /// They replace those from [updateRoute], so turn it off if yours are better.
  final bool updatesTraffic;

  /// Adds the traffic to each route that the user gets and to the
  /// [alternatives], from any source, such as [TrafficService.addTraffic].
  ///
  /// It gets the routes as they were before, without what it added the last
  /// time, see [routeWithoutTraffic].
  final TrafficRequest? requestTraffic;

  /// How often to call [requestTraffic] on the same route. Null for only once.
  final Duration? trafficInterval;

  /// Finds the [alerts] of each route. Pass a function of your own to add
  /// others, or one that returns an empty list for none.
  final AlertFinder findAlerts;

  /// How many meters before an alert the user gets to know about it.
  final double alertDistance;

  /// Requests the traffic lights and signs of each route that the user gets,
  /// from any source, such as [TrafficControlService.requestTrafficControls].
  /// Without it, the [trafficControls] are those that came with the route. The
  /// toll booths of the route stay, unless it returns some too.
  final TrafficControlRequest? requestTrafficControls;

  /// How long to wait for a location before the controller estimates the
  /// position. [NavigationSession.estimation] decides how.
  final Duration estimateAfter;

  /// How long to wait for a location until the [gpsSignal] is lost.
  final Duration gpsTimeout;

  /// Whether a bad signal is [GpsSignal.tunnel] while the route is in a tunnel,
  /// so that the user gets no warning. It needs the [NavigationRoute.sections].
  final bool expectsTunnels;

  NavigationSession? _session;
  StreamSubscription<DeviceLocation>? _subscription;
  TripState? _state;

  /// Whether the user drives without a route, and the last location then.
  bool _isFreeDrive = false;
  DeviceLocation? _freeLocation;
  double _freeMaxAccuracy = 0;

  /// The direction of a drive without a route, and where to measure it from.
  double? _freeCourse;
  GeoPoint? _freeCourseFrom;
  bool _isMuted = false;

  /// Estimates the position while there is no location.
  Timer? _timer;

  /// The time since the last location. The clock of the GPS can differ from the
  /// one of the device.
  final Stopwatch _sinceLocation = clock.stopwatch();

  /// The time since the last location, also if it was too inaccurate.
  final Stopwatch _sinceSignal = clock.stopwatch();
  GpsSignal? _gpsSignal;

  /// The [gpsSignal] that [onEvent] knows.
  GpsSignal? _knownSignal;

  /// The last location, also if it was too inaccurate, and its speed.
  DeviceLocation? _signal;
  double? _signalSpeed;

  /// Whether the user was moving, but no location arrived for a while.
  bool _isSignalOld = false;

  /// What to tell [onEvent] after the next notification.
  final List<NavigationEvent> _events = [];

  /// The next waypoint in the last state. Null before the first state on a
  /// route.
  int? _nextWaypoint;

  /// Where the last waypoint is that the user reached.
  GeoPoint? _lastReached;

  /// The instructions that the user already heard. An estimate can be ahead of
  /// the next location, so an earlier one can come back.
  final Set<SpokenInstruction> _spoken = Set.identity();

  /// The time since the last call of [requestRoute].
  Stopwatch? _sinceReroute;

  /// How often [requestRoute] failed since its last answer.
  int _rerouteErrors = 0;

  /// Where the last call of [requestRoute] started, unless it failed.
  GeoPoint? _reroutedAt;

  /// The requests for a route after leaving the one before, for
  /// [changeWaypoints], for other routes, and for traffic lights.
  final _newRoute = LatestRequest();
  final _newWaypoints = LatestRequest();
  final _newAlternatives = LatestRequest();
  final _newTrafficControls = LatestRequest();
  final _newTraffic = LatestRequest();

  final Stopwatch _sinceTraffic = clock.stopwatch();

  /// The routes before [requestTraffic] added something to them.
  final _withoutTraffic = Expando<NavigationRoute>();

  /// All alternatives, also those that the user just passed.
  List<RouteAlternative> _alternatives = const [];

  /// The current route from the last answer with [_alternatives], which can
  /// have another time than [route].
  NavigationRoute? _latestRoute;

  /// The time since the last request for alternatives, or the start.
  final Stopwatch _sinceAlternatives = clock.stopwatch();

  List<TrafficControl> _trafficControls = const [];
  final _alerts = RouteAlerts();

  /// Whether the last change was to an alternative that the user took. If the
  /// user is off that one too, a new route is better than changing back.
  bool _tookAlternative = false;

  /// The trip, or null if there is none. Use [NavigationSession.toJson] to save
  /// it.
  NavigationSession? get session => _session;

  /// The state of the trip, or null before the first location and after [stop].
  /// It stays after the arrival.
  TripState? get state => _state;

  /// Whether the user drives without a route, see [startFreeDrive].
  bool get isFreeDrive => _isFreeDrive;

  /// The last location of the device that was accurate enough, or null before
  /// the first one. Without a route, it can be an inaccurate one until then.
  DeviceLocation? get location =>
      _isFreeDrive ? _freeLocation : _state?.location;

  /// The direction of travel in degrees, clockwise from north, or the one of
  /// the road on a route. It stays while the user stands. Null if unknown.
  double? get course => _isFreeDrive ? _freeCourse : _state?.course;

  /// The speed that the device reports in meters per second. Null if it is
  /// unknown, and while there is no usable location.
  double? get speed {
    if (_gpsSignal != .good || _isSignalOld) return null;
    return location?.knownSpeed;
  }

  /// The radius in meters around the user that the device reported last, also
  /// if that is too inaccurate to use. Null while the [gpsSignal] is lost.
  double? get accuracy => _gpsSignal == .lost ? null : _signal?.accuracy;

  /// The route, or null while there is no trip.
  NavigationRoute? get route => _session?.route;

  /// The [route] without what [requestTraffic] added to it.
  NavigationRoute? get routeWithoutTraffic => switch (route) {
    final route? => _withoutTraffic[route] ?? route,
    null => null,
  };

  /// The other routes that the user can still take. See [chooseAlternative].
  ///
  /// The controller also changes to one of them if the user just takes it, see
  /// [followsAlternatives].
  List<RouteAlternative> get alternatives {
    final state = _state;
    if (state?.status == .offRoute || state?.status == .arrived) {
      return const [];
    }
    final distance = state?.distanceOnRoute ?? 0;
    return [
      for (final alternative in _alternatives)
        if (alternative.forkDistance > distance) alternative,
    ];
  }

  /// The traffic lights and signs that are ahead of the user, with the next one
  /// first. See [requestTrafficControls].
  List<TrafficControl> get trafficControls {
    final distance = _state?.distanceOnRoute ?? 0;
    return [
      for (final control in _trafficControls)
        if (control.distance > distance) control,
    ];
  }

  /// What the user should know about ahead, with the next one first. See
  /// [findAlerts].
  ///
  /// Incidents that are over, or that start after the user has passed them, are
  /// left out.
  List<RouteAlert> get alerts => _alerts.from(_state?.distanceOnRoute ?? 0);

  /// The one of the [alerts] to show now: the next one within the
  /// [alertDistance], or the one that the user is in. Null if there is none,
  /// and off the route.
  RouteAlert? get currentAlert => switch (_state) {
    TripState(status: .onRoute, :final distanceOnRoute) => _alerts.currentAt(
      distanceOnRoute,
      alertDistance,
    ),
    _ => null,
  };

  /// How good the locations are. Null before the first one and after the trip.
  ///
  /// Some devices send no locations while the user stands, so the signal is
  /// only lost if the user was moving.
  GpsSignal? get gpsSignal => switch (_gpsSignal) {
    .lost || .weak when expectsTunnels && _isNearTunnel => .tunnel,
    final signal => signal,
  };

  /// The tunnel that the user is in, or null. It needs the
  /// [NavigationRoute.sections].
  RouteSection? get tunnel => switch (_state) {
    TripState(status: .onRoute, :final route, :final distanceOnRoute) =>
      route.sectionAt(distanceOnRoute, .tunnel),
    _ => null,
  };

  /// Whether the user is in a tunnel, or has just left it. A device needs some
  /// time to find the signal again.
  bool get _isNearTunnel => switch (_state) {
    TripState(status: .onRoute, :final route, :final distanceOnRoute) =>
      route.sections.any(
        (section) =>
            section.type == .tunnel &&
            section.distance <= distanceOnRoute &&
            distanceOnRoute < section.endDistance + _afterTunnel,
      ),
    _ => false,
  };

  static const _afterTunnel = 200.0;

  /// Whether a new route is on its way, because the user left the current one.
  bool get isRerouting => _newRoute.isRunning;

  /// Whether a route over other waypoints is on its way, see
  /// [changeWaypoints].
  bool get isChangingWaypoints => _newWaypoints.isRunning;

  /// Whether [onSpokenInstruction] is not called.
  bool get isMuted => _isMuted;

  set isMuted(bool value) {
    if (value == _isMuted) return;
    _isMuted = value;
    notifyListeners();
  }

  /// Navigates with [session] and the [locations] of the device, until the user
  /// arrives or [stop] is called. It ends the current trip, if there is one.
  ///
  /// The [alternatives] are other routes to the same destination, which the
  /// user can change to.
  void start(
    NavigationSession session,
    Stream<DeviceLocation> locations, {
    List<NavigationRoute> alternatives = const [],
  }) {
    stop();
    _session = session;
    _state = session.state;
    _nextWaypoint = session.state?.nextWaypointIndex;
    unawaited(_loadTrafficControls(session.route));
    _compare(alternatives);
    unawaited(_loadTraffic());
    _sinceAlternatives
      ..reset()
      ..start();
    _listen(locations);
    notifyListeners();
  }

  /// Follows the user without a route, until [start] or [stop] is called. It
  /// ends the current trip, if there is one.
  ///
  /// The [location] stays where it is for locations that are less accurate than
  /// [maxAccuracy] in meters, unless the one before was even less accurate.
  void startFreeDrive(
    Stream<DeviceLocation> locations, {
    double maxAccuracy = 50,
  }) {
    stop();
    _isFreeDrive = true;
    _freeMaxAccuracy = maxAccuracy;
    _listen(locations);
    notifyListeners();
  }

  void _listen(Stream<DeviceLocation> locations) {
    _subscription = locations.listen(
      _onLocation,
      onError: _reportError,
      onDone: _stopTimer,
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _estimate());
  }

  /// Requests a route from the user over other [waypoints] to the last of them,
  /// and goes on with it. Use it to add or remove a stop, or to change the
  /// destination. [TripState.remainingWaypoints] are the current ones.
  ///
  /// Throws the errors of [requestRoute], and a [TimeoutException] after the
  /// [rerouteTimeout]. The trip goes on then.
  ///
  /// Throws a [StateError] without a [requestRoute], before the first location,
  /// and after the arrival.
  Future<WaypointsChange> changeWaypoints(List<RoutePoint> waypoints) async {
    final requestRoute = this.requestRoute;
    final state = _state;
    if (requestRoute == null) throw StateError('There is no requestRoute.');
    if (state == null) throw StateError('There is no location yet.');
    if (state.status == .arrived) throw StateError('The trip has ended.');
    if (waypoints.isEmpty) {
      throw ArgumentError.value(waypoints, 'waypoints', 'needs a destination');
    }
    // A route over the old waypoints is no longer needed.
    _cancelReroute();
    final answer = _newWaypoints.run(
      () => requestRoute(state.location, waypoints),
      timeout: rerouteTimeout,
    );
    notifyListeners();
    final (List<NavigationRoute>,)? routes;
    try {
      routes = await answer;
    } on Object {
      notifyListeners();
      rethrow;
    }
    if (routes == null) return .canceled;
    _rerouteErrors = 0;
    if (routes.$1 case [final route, ...final alternatives]) {
      _changeRoute(route, alternatives, .waypoints);
      return .changed;
    }
    notifyListeners();
    return .noRoute;
  }

  /// Ends the wait after errors of [requestRoute], for example when the
  /// connection is back. If the user is off the route, it requests a new one at
  /// once.
  void retryReroute() {
    if (_rerouteErrors == 0 || isRerouting) return;
    _rerouteErrors = 0;
    _sinceReroute = null;
    final state = _state;
    if (state?.status != .offRoute || isChangingWaypoints) return;
    unawaited(_reroute(state!));
    notifyListeners();
  }

  /// Goes on with [route] from the current location, for example with one that
  /// the user chose. It also replaces a route that is on its way, and the
  /// [alternatives].
  ///
  /// Throws a [StateError] if there is no trip, or if the user has arrived.
  /// Call [start] then.
  void replaceRoute(
    NavigationRoute route, {
    List<NavigationRoute> alternatives = const [],
  }) => _replaceRoute(route, alternatives, .replaced);

  void _replaceRoute(
    NavigationRoute route,
    List<NavigationRoute> alternatives,
    RouteChangeReason reason,
  ) {
    final session = _session;
    if (session == null) throw StateError('There is no trip.');
    if (_state?.status == .arrived) throw StateError('The trip has ended.');
    _cancelReroute();
    _newWaypoints.cancel();
    _changeRoute(route, alternatives, reason);
  }

  /// Goes on with other data along the same route, for example with the traffic
  /// of another service. Create it with [NavigationRoute.copyWith] from
  /// [NavigationController.route], or from [routeWithoutTraffic] if there is
  /// [requestTraffic], which then adds the traffic to it again.
  ///
  /// The [alternatives] keep their times, and are compared with the new ones.
  ///
  /// Throws an [ArgumentError] if the line of [route] is another one, and a
  /// [StateError] if there is no trip.
  void updateRoute(NavigationRoute route) {
    _updateRoute(route, [for (final other in _alternatives) other.route]);
    unawaited(_loadTraffic());
  }

  void _updateRoute(
    NavigationRoute route,
    List<NavigationRoute> alternatives,
  ) {
    final session = _session;
    if (session == null) throw StateError('There is no trip.');
    final previous = session.route;
    session.updateRoute(route);
    _latestRoute = null;
    if (!identical(route.trafficControls, previous.trafficControls)) {
      _sortTrafficControls(route.trafficControls);
    }
    _updateAlerts(route);
    _compare(alternatives);
    final state = _state;
    if (state == null) return notifyListeners();
    _state = state.isEstimated
        ? session.estimate(state.location.time.add(_sinceLocation.elapsed))
        : session.state;
    _notify();
  }

  /// Changes to one of the [alternatives]. The current route becomes one of
  /// them.
  ///
  /// Throws as [replaceRoute] does.
  void chooseAlternative(RouteAlternative alternative) => _replaceRoute(
    alternative.route,
    [
      ?_latestRoute ?? route,
      for (final other in _alternatives)
        if (other.route != alternative.route) other.route,
    ],
    .alternative,
  );

  void _changeRoute(
    NavigationRoute route,
    List<NavigationRoute> alternatives,
    RouteChangeReason reason,
  ) {
    _newAlternatives.cancel();
    final state = _session?.changeRoute(route);
    // Compare from the place of the user on the new route.
    _state = state;
    // Those that wait are about the old route.
    _events.removeWhere((event) => event is AlertAhead);
    unawaited(_loadTrafficControls(route));
    _compare(alternatives);
    unawaited(_loadTraffic());
    _events.add(RouteChanged(route: route, reason: reason));
    _nextWaypoint = null;
    _setState(state);
  }

  void _compare(List<NavigationRoute> routes) {
    final current = route;
    if (current == null) return;
    final (:alternatives, :latest) = RouteAlternative.compareAll(
      current,
      routes,
      distance: _state?.distanceOnRoute ?? 0,
    );
    _alternatives = alternatives;
    _latestRoute = latest;
  }

  /// Ends the trip and forgets its [state] and [route].
  void stop() {
    _stopListening();
    _cancelRequests();
    _sinceReroute = null;
    _rerouteErrors = 0;
    _reroutedAt = null;
    _spoken.clear();
    _alternatives = const [];
    _latestRoute = null;
    _trafficControls = const [];
    _alerts.clear();
    _events.clear();
    _nextWaypoint = null;
    _lastReached = null;
    _tookAlternative = false;
    _sinceAlternatives.stop();
    if (_session == null && !_isFreeDrive) return;
    _isFreeDrive = false;
    _freeLocation = null;
    _freeCourse = null;
    _freeCourseFrom = null;
    _session = null;
    _state = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _stopListening();
    _cancelRequests();
    _events.clear();
    super.dispose();
  }

  void _cancelRequests() {
    _cancelReroute();
    _newWaypoints.cancel();
    _newAlternatives.cancel();
    _newTraffic.cancel();
    _newTrafficControls.cancel();
  }

  void _cancelReroute() {
    // There was no answer yet, so the next request can start at the same place.
    if (_newRoute.isRunning) _reroutedAt = null;
    _newRoute.cancel();
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _stopListening() {
    _stopTimer();
    _sinceLocation
      ..stop()
      ..reset();
    _gpsSignal = null;
    _knownSignal = null;
    _signal = null;
    _signalSpeed = null;
    _isSignalOld = false;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _onLocation(DeviceLocation location) {
    final session = _session;
    final maxAccuracy = session?.maxAccuracy ?? _freeMaxAccuracy;
    _sinceSignal
      ..reset()
      ..start();
    _gpsSignal = location.accuracy > maxAccuracy ? .weak : .good;
    _signalSpeed =
        location.knownSpeed ?? _speedBetween(_signal, location) ?? _signalSpeed;
    _signal = location;
    _isSignalOld = false;
    if (session == null) {
      if (_gpsSignal == .good ||
          location.accuracy <= (_freeLocation?.accuracy ?? double.infinity)) {
        _freeLocation = location;
        final course = location.courseFrom(_freeCourseFrom);
        if (course != null || _freeCourseFrom == null) {
          _freeCourseFrom = location.position;
        }
        _freeCourse = course ?? _freeCourse;
      }
      return _notify();
    }
    final state = session.update(location);
    // The timer goes on with the estimates after an inaccurate location.
    if (!state.isEstimated) {
      _sinceLocation
        ..reset()
        ..start();
    }
    _setState(state);
  }

  static double? _speedBetween(DeviceLocation? from, DeviceLocation to) {
    if (from == null) return null;
    final seconds =
        to.time.difference(from.time).inMicroseconds /
        Duration.microsecondsPerSecond;
    return seconds > 0 ? from.position.distanceTo(to.position) / seconds : null;
  }

  void _estimate() {
    _checkSignal();
    final session = _session;
    final last = session?.state;
    if (session == null || last == null) return;
    final elapsed = _sinceLocation.elapsed;
    if (elapsed < estimateAfter) return;
    final state = session.estimate(last.location.time.add(elapsed))!;
    // Some devices send no locations while the user stands, so the last one is
    // still right then.
    final isNew = state.isEstimated && !(_state?.isEstimated ?? false);
    if (state.distanceOnRoute != _state?.distanceOnRoute ||
        (isNew && _isMoving)) {
      _setState(state);
    }
  }

  void _checkSignal() {
    if (_gpsSignal == null || !_isMoving) return;
    final elapsed = _sinceSignal.elapsed;
    if (elapsed >= gpsTimeout && _gpsSignal != .lost) {
      _gpsSignal = .lost;
      _notify();
    }
    if (elapsed >= estimateAfter && !_isSignalOld) {
      _isSignalOld = true;
      notifyListeners();
    }
  }

  /// Whether the user was moving at the last location.
  bool get _isMoving => (_signalSpeed ?? 0) > 1;

  void _setState(TripState? state) {
    _state = state;
    switch (state?.status) {
      case .onRoute:
        _cancelReroute();
        _tookAlternative = false;
        _speak(state!.spokenInstruction);
        unawaited(_requestAlternatives(state));
        _refreshTraffic(state);
      case .offRoute:
        // The user needs them again after coming back.
        _spoken.clear();
        // The route on its way starts here too.
        if (!isChangingWaypoints) {
          if (_takeAlternative(state!)) return;
          unawaited(_reroute(state));
        }
      case .arrived:
        _speak(state!.spokenInstruction);
        // The voice can start the next trip.
        if (!identical(state, _state)) return;
        _cancelReroute();
        _newWaypoints.cancel();
        _stopListening();
      case null:
        break;
    }
    // The voice can end the trip, or an alternative replaced the route. Both
    // have told the app already.
    if (!identical(state, _state)) return;
    if (state != null) _checkWaypoints(state);
    _notify();
  }

  void _checkWaypoints(TripState state) {
    final TripState(:nextWaypointIndex, :route, :status) = state;
    final first = _nextWaypoint ?? _firstNewWaypoint(state);
    _nextWaypoint = nextWaypointIndex;
    for (var i = first; i < nextWaypointIndex; i++) {
      if (i < route.waypoints.length - 1) {
        final waypoint = route.waypoints[i];
        _lastReached = waypoint.position;
        _events.add(WaypointReached(waypoint: waypoint, index: i));
      }
    }
    if (status == .arrived) _events.add(const DestinationReached());
  }

  /// The first waypoint that the user reaches with the first [state] on a
  /// route, or the next one. A route can start close to a stop, but it can also
  /// have stops that the user reached on the route before.
  int _firstNewWaypoint(TripState state) {
    final TripState(:nextWaypointIndex, :route, :distanceOnRoute) = state;
    final arrivalDistance = _session!.arrivalDistance;
    // The user starts at the first one.
    var i = min(1, nextWaypointIndex);
    for (; i < nextWaypointIndex; i++) {
      final Waypoint(:index, :position) = route.waypoints[i];
      final isBehind =
          route.distanceAt(index) < distanceOnRoute - arrivalDistance;
      final wasReached = switch (_lastReached) {
        final last? => last.distanceTo(position) < arrivalDistance,
        null => false,
      };
      if (!isBehind && !wasReached) break;
    }
    return i;
  }

  /// Tells the app about the new state, and then what happened.
  void _notify() {
    if (gpsSignal case final signal? when signal != _knownSignal) {
      _knownSignal = signal;
      _events.insert(0, GpsSignalChanged(signal));
    }
    if (_state case TripState(status: .onRoute, :final distanceOnRoute)) {
      _events.addAll([
        for (final alert in _alerts.announce(distanceOnRoute, alertDistance))
          AlertAhead(alert),
      ]);
    }
    notifyListeners();
    // A callback can end the trip, which clears the events.
    while (_events.isNotEmpty) {
      final event = _events.removeAt(0);
      onEvent?.call(event);
    }
  }

  void _speak(SpokenInstruction? instruction) {
    if (instruction == null || !_spoken.add(instruction)) return;
    if (!_isMuted) onSpokenInstruction?.call(instruction);
  }

  /// Changes to the alternative that the user took, if there is one.
  bool _takeAlternative(TripState state) {
    // In the wrong direction, they are still on the line of the route.
    if (!followsAlternatives || _tookAlternative || state.isWrongWay) {
      return false;
    }
    final rule = _session!.offRouteRule;
    for (final alternative in _alternatives) {
      if ((alternative.forkDistance - state.distanceOnRoute).abs() < 500 &&
          alternative.isTakenAt(state.location, rule)) {
        _tookAlternative = true;
        chooseAlternative(alternative);
        return true;
      }
    }
    return false;
  }

  Future<void> _requestAlternatives(TripState state) async {
    final requestRoute = this.requestRoute;
    final interval = alternativesInterval;
    if (requestRoute == null || interval == null || state.isEstimated) return;
    if (_newAlternatives.isRunning || _sinceAlternatives.elapsed < interval) {
      return;
    }
    _sinceAlternatives.reset();
    try {
      final answer = await _newAlternatives.run(
        () => requestRoute(state.location, state.remainingWaypoints),
        timeout: rerouteTimeout,
      );
      if (answer == null || _state?.status != .onRoute) return;
      _compare(answer.$1);
      NavigationRoute? updated;
      if (_latestRoute case final latest? when updatesTraffic) {
        final current = routeWithoutTraffic!;
        updated = updateRouteData(
          current,
          latest,
          distance: _state!.distanceOnRoute,
        );
        if (updated != current && requestTraffic == null) {
          _updateRoute(updated, [
            for (final other in _alternatives) other.route,
          ]);
        }
      }
      notifyListeners();
      // The new routes have none yet, and the current one gets both at once.
      unawaited(_loadTraffic(updated));
    } on Object catch (error, stackTrace) {
      _reportError(error, stackTrace);
    }
  }

  /// Adds the traffic to all routes, and the data of [update] to the current
  /// one, if there is some.
  Future<void> _loadTraffic([NavigationRoute? update]) async {
    final requestTraffic = this.requestTraffic;
    final route = this.route;
    if (requestTraffic == null || route == null) return;
    _sinceTraffic
      ..reset()
      ..start();
    final errors = <(Object, StackTrace)>[];
    Future<NavigationRoute> addTo(
      NavigationRoute route, [
      NavigationRoute? update,
    ]) async {
      final plain = update ?? _withoutTraffic[route] ?? route;
      try {
        final busy = await requestTraffic(plain).timeout(rerouteTimeout);
        if (!busy.hasLineOf(plain)) {
          throw StateError('requestTraffic returned a route with another line');
        }
        if (busy != plain) _withoutTraffic[busy] = plain;
        return busy;
      } on Object catch (error, stackTrace) {
        errors.add((error, stackTrace));
        // The traffic from before is better than none.
        return route;
      }
    }

    final answer = await _newTraffic.run(
      () => Future.wait([
        addTo(route, update),
        for (final other in _alternatives) addTo(other.route),
      ]),
    );
    if (answer == null || _state?.status == .arrived) return;
    final [updated, ...others] = answer.$1;
    _updateRoute(updated, [
      // The user can have passed some of them meanwhile.
      for (final RouteAlternative(:route) in _alternatives)
        others.where(route.hasLineOf).firstOrNull ?? route,
    ]);
    for (final (error, stackTrace) in errors) {
      _reportError(error, stackTrace);
    }
  }

  void _refreshTraffic(TripState state) {
    final interval = trafficInterval;
    if (interval == null || state.status != .onRoute || state.isEstimated) {
      return;
    }
    if (!_newTraffic.isRunning && _sinceTraffic.elapsed >= interval) {
      unawaited(_loadTraffic());
    }
  }

  /// Finds the alerts of [route], also about the [trafficControls] of another
  /// source.
  void _updateAlerts(NavigationRoute route) => _alerts.update(
    route,
    findAlerts(route.copyWith(trafficControls: _trafficControls)),
  );

  Future<void> _loadTrafficControls(NavigationRoute route) async {
    _sortTrafficControls(route.trafficControls);
    _updateAlerts(route);
    _newTrafficControls.cancel();
    final requestTrafficControls = this.requestTrafficControls;
    if (requestTrafficControls == null) return;
    try {
      final controls = await _newTrafficControls.run(
        () => requestTrafficControls(route),
      );
      if (controls == null) return;
      _sortTrafficControls([
        ...controls.$1,
        // Services for traffic lights don't know them.
        if (!controls.$1.any((control) => control.type == .tollBooth))
          for (final control in route.trafficControls)
            if (control.type == .tollBooth) control,
      ]);
      // It can have newer traffic by now.
      _updateAlerts(this.route ?? route);
      notifyListeners();
    } on Object catch (error, stackTrace) {
      _reportError(error, stackTrace);
    }
  }

  void _sortTrafficControls(List<TrafficControl> controls) =>
      _trafficControls = [...controls]
        ..sort((a, b) => a.distance.compareTo(b.distance));

  /// How long to wait after the last call of [requestRoute].
  Duration get _rerouteWait {
    var wait = rerouteInterval;
    for (var i = 1; i < _rerouteErrors && wait < maxRerouteInterval; i++) {
      wait = wait == .zero ? const .new(seconds: 1) : wait * 2;
      if (wait > maxRerouteInterval) return maxRerouteInterval;
    }
    return wait;
  }

  Future<void> _reroute(TripState state) async {
    final requestRoute = this.requestRoute;
    if (requestRoute == null || isRerouting) return;
    if (_sinceReroute case final last? when last.elapsed < _rerouteWait) {
      return;
    }
    final position = state.location.position;
    if (_reroutedAt case final last?
        when last.distanceTo(position) < rerouteDistance) {
      return;
    }
    _sinceReroute = clock.stopwatch()..start();
    _reroutedAt = position;
    final (List<NavigationRoute>,)? routes;
    try {
      routes = await _newRoute.run(
        () => requestRoute(state.location, state.remainingWaypoints),
        timeout: rerouteTimeout,
      );
    } on Object catch (error, stackTrace) {
      _reroutedAt = null;
      _rerouteErrors++;
      notifyListeners();
      return _reportError(error, stackTrace);
    }
    if (routes == null) return;
    _rerouteErrors = 0;
    if (routes.$1 case [final route, ...final alternatives]) {
      _changeRoute(route, alternatives, .offRoute);
    } else {
      notifyListeners();
    }
  }

  void _reportError(Object error, StackTrace stackTrace) {
    if (onError case final onError?) return onError(error, stackTrace);
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'navigation_engine',
        context: ErrorDescription('while navigating'),
      ),
    );
  }
}
