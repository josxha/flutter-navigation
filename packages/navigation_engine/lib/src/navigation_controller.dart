/// @docImport 'package:navigation_engine/src/routing/routing_service.dart';
/// @docImport 'package:navigation_engine/src/routing/traffic_control_service.dart';
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/gps_signal.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/latest_request.dart';
import 'package:navigation_engine/src/navigation_session.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_alternative.dart';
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
    this.onError,
    this.rerouteInterval = const Duration(seconds: 10),
    this.rerouteDistance = 50,
    this.rerouteTimeout = const Duration(seconds: 30),
    this.alternativesInterval,
    this.followsAlternatives = true,
    this.requestTrafficControls,
    this.estimateAfter = const Duration(seconds: 3),
    this.gpsTimeout = const Duration(seconds: 10),
  });

  /// Requests a new route while the user is off the current one, such as
  /// [RoutingService.reroute]. Without it, the controller keeps the route.
  ///
  /// With [alternativesInterval], it is also called on the route.
  final RouteRequest? requestRoute;

  /// Called once for each instruction to speak, unless [isMuted].
  final ValueChanged<SpokenInstruction>? onSpokenInstruction;

  /// Called with errors of the locations and of [requestRoute]. The navigation
  /// goes on. By default, Flutter reports them.
  final void Function(Object error, StackTrace stackTrace)? onError;

  /// How long to wait between two calls of [requestRoute].
  final Duration rerouteInterval;

  /// How many meters the user has to move between two calls of [requestRoute],
  /// as the answer would be the same. After an error, the next call only waits
  /// for the [rerouteInterval].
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

  /// Requests the traffic lights and signs of each route that the user gets,
  /// from any source, such as [TrafficControlService.requestTrafficControls].
  /// Without it, the [trafficControls] are those that came with the route.
  final TrafficControlRequest? requestTrafficControls;

  /// How long to wait for a location before the controller estimates the
  /// position. [NavigationSession.estimation] decides how.
  final Duration estimateAfter;

  /// How long to wait for a location until the [gpsSignal] is lost.
  final Duration gpsTimeout;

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

  /// The last location, also if it was too inaccurate, and its speed.
  DeviceLocation? _signal;
  double? _signalSpeed;

  /// Whether the user was moving, but no location arrived for a while.
  bool _isSignalOld = false;

  /// The instructions that the user already heard. An estimate can be ahead of
  /// the next location, so an earlier one can come back.
  final Set<SpokenInstruction> _spoken = Set.identity();

  /// The time since the last call of [requestRoute].
  Stopwatch? _sinceReroute;

  /// Where the last call of [requestRoute] started, unless it failed.
  GeoPoint? _reroutedAt;

  /// The requests for a route after leaving the one before, for
  /// [changeWaypoints], for other routes, and for traffic lights.
  final _newRoute = LatestRequest();
  final _newWaypoints = LatestRequest();
  final _newAlternatives = LatestRequest();
  final _newTrafficControls = LatestRequest();

  /// All alternatives, also those that the user just passed.
  List<RouteAlternative> _alternatives = const [];

  /// The current route from the last answer with [_alternatives], which can
  /// have another time than [route].
  NavigationRoute? _latestRoute;

  /// The time since the last request for alternatives, or the start.
  final Stopwatch _sinceAlternatives = clock.stopwatch();

  List<TrafficControl> _trafficControls = const [];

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

  /// How good the locations are. Null before the first one and after the trip.
  ///
  /// Some devices send no locations while the user stands, so the signal is
  /// only lost if the user was moving.
  GpsSignal? get gpsSignal => _gpsSignal;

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
    _compare(alternatives);
    unawaited(_loadTrafficControls(session.route));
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
    if (routes.$1 case [final route, ...final alternatives]) {
      _changeRoute(route, alternatives);
      return .changed;
    }
    notifyListeners();
    return .noRoute;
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
  }) {
    final session = _session;
    if (session == null) throw StateError('There is no trip.');
    if (_state?.status == .arrived) throw StateError('The trip has ended.');
    _cancelReroute();
    _newWaypoints.cancel();
    _changeRoute(route, alternatives);
  }

  /// Changes to one of the [alternatives]. The current route becomes one of
  /// them.
  ///
  /// Throws as [replaceRoute] does.
  void chooseAlternative(RouteAlternative alternative) => replaceRoute(
    alternative.route,
    alternatives: [
      ?_latestRoute ?? route,
      for (final other in _alternatives)
        if (other.route != alternative.route) other.route,
    ],
  );

  void _changeRoute(NavigationRoute route, List<NavigationRoute> alternatives) {
    _newAlternatives.cancel();
    final state = _session?.changeRoute(route);
    // Compare from the place of the user on the new route.
    _state = state;
    _compare(alternatives);
    unawaited(_loadTrafficControls(route));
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
    _reroutedAt = null;
    _spoken.clear();
    _alternatives = const [];
    _latestRoute = null;
    _trafficControls = const [];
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
    super.dispose();
  }

  void _cancelRequests() {
    _cancelReroute();
    _newWaypoints.cancel();
    _newAlternatives.cancel();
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
      return notifyListeners();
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
      notifyListeners();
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
        _cancelReroute();
        _newWaypoints.cancel();
        _stopListening();
      case null:
        break;
    }
    notifyListeners();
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
      notifyListeners();
    } on Object catch (error, stackTrace) {
      _reportError(error, stackTrace);
    }
  }

  Future<void> _loadTrafficControls(NavigationRoute route) async {
    _sortTrafficControls(route.trafficControls);
    _newTrafficControls.cancel();
    final requestTrafficControls = this.requestTrafficControls;
    if (requestTrafficControls == null) return;
    try {
      final controls = await _newTrafficControls.run(
        () => requestTrafficControls(route),
      );
      if (controls == null) return;
      _sortTrafficControls(controls.$1);
      notifyListeners();
    } on Object catch (error, stackTrace) {
      _reportError(error, stackTrace);
    }
  }

  void _sortTrafficControls(List<TrafficControl> controls) =>
      _trafficControls = [...controls]
        ..sort((a, b) => a.distance.compareTo(b.distance));

  Future<void> _reroute(TripState state) async {
    final requestRoute = this.requestRoute;
    if (requestRoute == null || isRerouting) return;
    if (_sinceReroute case final last? when last.elapsed < rerouteInterval) {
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
      notifyListeners();
      return _reportError(error, stackTrace);
    }
    if (routes == null) return;
    if (routes.$1 case [final route, ...final alternatives]) {
      _changeRoute(route, alternatives);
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
