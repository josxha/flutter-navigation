/// @docImport 'package:navigation_engine/src/routing/routing_service.dart';
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/navigation_session.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/trip_state.dart';

/// Requests a route from the location [from] over the [waypoints] that are
/// left, or returns null if there is none.
typedef RouteRequest = Future<NavigationRoute?> Function(
  DeviceLocation from,
  List<Waypoint> waypoints,
);

/// Navigates with the locations of the device.
///
/// It notifies its listeners whenever the trip changes, estimates the position
/// while there is no location, and requests a new route when the user leaves
/// the current one.
class NavigationController extends ChangeNotifier {
  /// Creates a controller. Call [start] to navigate.
  new({
    this.requestRoute,
    this.onSpokenInstruction,
    this.onError,
    this.rerouteInterval = const Duration(seconds: 10),
    this.rerouteDistance = 50,
    this.rerouteTimeout = const Duration(seconds: 30),
  });

  /// Requests a new route while the user is off the current one, such as
  /// [RoutingService.reroute]. Without it, the controller keeps the route. To
  /// offer a choice of routes, let the user choose one in here.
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

  /// How long to wait for a location before the controller estimates.
  static const _patience = Duration(seconds: 3);

  NavigationSession? _session;
  StreamSubscription<DeviceLocation>? _subscription;
  TripState? _state;
  bool _isMuted = false;
  bool _isRerouting = false;

  /// Estimates the position while there is no location.
  Timer? _timer;

  /// The time since the last location. The clock of the GPS can differ from the
  /// one of the device.
  final Stopwatch _sinceLocation = clock.stopwatch();

  /// The instructions that the user already heard. An estimate can be ahead of
  /// the next location, so an earlier one can come back.
  final Set<SpokenInstruction> _spoken = Set.identity();

  /// The time since the last call of [requestRoute].
  Stopwatch? _sinceReroute;

  /// Where the last call of [requestRoute] started, unless it failed.
  GeoPoint? _reroutedAt;

  /// Gives up the call of [requestRoute].
  Timer? _rerouteTimer;

  /// Counts the calls of [requestRoute] that started or are no longer needed,
  /// so that only the latest one changes the route.
  int _request = 0;

  /// The trip, or null if there is none. Use [NavigationSession.toJson] to save
  /// it.
  NavigationSession? get session => _session;

  /// The state of the trip, or null before the first location and after [stop].
  /// It stays after the arrival.
  TripState? get state => _state;

  /// The route, or null while there is no trip.
  NavigationRoute? get route => _session?.route;

  /// Whether a new route is on its way, because the user left the current one.
  bool get isRerouting => _isRerouting;

  /// Whether [onSpokenInstruction] is not called.
  bool get isMuted => _isMuted;

  set isMuted(bool value) {
    if (value == _isMuted) return;
    _isMuted = value;
    notifyListeners();
  }

  /// Navigates with [session] and the [locations] of the device, until the user
  /// arrives or [stop] is called. It ends the current trip, if there is one.
  void start(NavigationSession session, Stream<DeviceLocation> locations) {
    stop();
    _session = session;
    _state = session.state;
    _subscription = locations.listen(
      _onLocation,
      onError: _reportError,
      onDone: _stopTimer,
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _estimate());
    notifyListeners();
  }

  /// Goes on with [route] from the current location, for example after the user
  /// added a stop. It also replaces a route that is on its way.
  ///
  /// Throws a [StateError] if there is no trip, or if the user has arrived.
  /// Call [start] then.
  void replaceRoute(NavigationRoute route) {
    final session = _session;
    if (session == null) throw StateError('There is no trip.');
    if (_state?.status == .arrived) throw StateError('The trip has ended.');
    _cancelRequest();
    _setState(session.changeRoute(route));
  }

  /// Ends the trip and forgets its [state] and [route].
  void stop() {
    _stopListening();
    _cancelRequest();
    _sinceReroute = null;
    _reroutedAt = null;
    _spoken.clear();
    if (_session == null) return;
    _session = null;
    _state = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _stopListening();
    _cancelRequest();
    super.dispose();
  }

  void _cancelRequest() {
    _request++;
    _isRerouting = false;
    _rerouteTimer?.cancel();
    _rerouteTimer = null;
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
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _onLocation(DeviceLocation location) {
    final session = _session;
    if (session == null) return;
    final state = session.update(location);
    // The timer goes on with the estimates after an inaccurate location.
    if (!state.isEstimated) {
      _sinceLocation
        ..reset()
        ..start();
    }
    _setState(state);
  }

  void _estimate() {
    final session = _session;
    final last = session?.state;
    if (session == null || last == null) return;
    final elapsed = _sinceLocation.elapsed;
    if (elapsed < _patience) return;
    final state = session.estimate(last.location.time.add(elapsed))!;
    if (state.isEstimated && state.distanceOnRoute != _state?.distanceOnRoute) {
      _setState(state);
    }
  }

  void _setState(TripState? state) {
    _state = state;
    switch (state?.status) {
      case .onRoute:
        // There was no answer yet, so ask again from the same place.
        if (_isRerouting) _reroutedAt = null;
        _cancelRequest();
        _speak(state!.spokenInstruction);
      case .offRoute:
        // The user needs them again after coming back.
        _spoken.clear();
        unawaited(_reroute(state!));
      case .arrived:
        _speak(state!.spokenInstruction);
        _cancelRequest();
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

  Future<void> _reroute(TripState state) async {
    final requestRoute = this.requestRoute;
    if (requestRoute == null || _isRerouting) return;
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
    _isRerouting = true;
    final request = ++_request;
    _rerouteTimer = Timer(rerouteTimeout, () {
      _cancelRequest();
      _reroutedAt = null;
      notifyListeners();
      _reportError(
        TimeoutException('No new route', rerouteTimeout),
        StackTrace.current,
      );
    });
    NavigationRoute? route;
    try {
      route = await requestRoute(state.location, state.remainingWaypoints);
    } on Object catch (error, stackTrace) {
      if (request != _request) return;
      _reroutedAt = null;
      _reportError(error, stackTrace);
    }
    if (request != _request) return;
    _cancelRequest();
    if (route == null) return notifyListeners();
    _setState(_session?.changeRoute(route));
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
