import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';

/// Locations that don't come from the GPS: a driver who follows the route of
/// the trip, or a car that the user drives.
class TripSimulation(
  final NavigationController _controller, {

  /// Whether a driver follows the route, instead of a car of the user.
  required final bool followsRoute,

  /// How much faster than in reality the driver is.
  final double speedFactor = 1,
}) extends ChangeNotifier {
  this {
    if (followsRoute) _controller.addListener(_follow);
  }

  final _locations = StreamController<DeviceLocation>();
  StreamSubscription<DeviceLocation>? _drive;
  Timer? _waiting;

  /// The route of the [_drive].
  NavigationRoute? _route;
  late DeviceLocation _last;

  /// Where the driver leaves the [_route].
  double? _leavesAt;
  bool _isGpsOff = false;

  /// The locations for the trip.
  Stream<DeviceLocation> get locations => _locations.stream;

  /// Whether the locations don't arrive.
  bool get isGpsOff => _isGpsOff;

  set isGpsOff(bool value) {
    _isGpsOff = value;
    notifyListeners();
  }

  /// Sends the [location] of the car.
  void send(DeviceLocation location) {
    _last = location;
    if (!_isGpsOff) _locations.add(location);
  }

  bool get canLeaveRoute =>
      followsRoute &&
      _leavesAt == null &&
      _controller.state?.status == .onRoute;

  /// Turns off the road at once.
  void leaveRoute() {
    if (!canLeaveRoute) return;
    _startDrive(
      leavesAt: max(_controller.state!.distanceOnRoute, 1),
      // Most roads go straight on.
      turn: 90,
    );
  }

  bool get canMissTurn => _nextTurn != null;

  /// Goes straight on at the next turn.
  void missTurn() {
    if (_nextTurn case final turn?) _startDrive(leavesAt: turn);
  }

  /// Where the next maneuver is that doesn't go straight on.
  double? get _nextTurn {
    if (!canLeaveRoute) return null;
    final TripState(:route, :stepIndex, :distanceOnRoute) = _controller.state!;
    for (final step in route.steps.skip(stepIndex + 1)) {
      final isTurn = switch (step) {
        RouteStep(maneuverType: .arrive || .depart) => false,
        RouteStep(maneuverModifier: null || .straight) => false,
        _ => true,
      };
      final distance = route.distanceAt(step.startIndex);
      if (isTurn && distance > distanceOnRoute) return distance;
    }
    return null;
  }

  /// Drives along the route of the trip, also after it changed.
  void _follow() {
    final route = _controller.route;
    if (route == null) {
      _route = null;
      return _stopDrive();
    }
    if (route.hasLineOf(_route)) {
      // New traffic changes the speed, but not of a driver who is leaving.
      if (_leavesAt != null || route.duration == _route?.duration) return;
    }
    _startDrive();
  }

  void _startDrive({double? leavesAt, double turn = 0}) {
    final route = _controller.route!;
    _route = route;
    _leavesAt = leavesAt;
    _stopDrive();
    _drive = SimulatedDrive(
      route,
      speedFactor: speedFactor,
      startDistance: _controller.state?.distanceOnRoute ?? 0,
      leavesRouteAt: leavesAt,
      leavingTurn: turn,
    ).play().listen(send, onDone: _onDriveEnd);
    notifyListeners();
  }

  void _onDriveEnd() {
    // The road beyond the turn was the route.
    if (_leavesAt != null && _controller.state?.status == .onRoute) {
      return _startDrive();
    }
    // Stands there until there is a new route, or until the arrival if the GPS
    // was off. A GPS goes on too.
    _waiting = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_controller.state?.status == .arrived) return timer.cancel();
      final DeviceLocation(:position, :accuracy, :course, :time) = _last;
      send(
        DeviceLocation(
          position: position,
          accuracy: accuracy,
          course: course,
          speed: 0,
          time: time.add(const Duration(seconds: 1)),
        ),
      );
    });
  }

  void _stopDrive() {
    unawaited(_drive?.cancel());
    _waiting?.cancel();
  }

  @override
  void dispose() {
    _controller.removeListener(_follow);
    _stopDrive();
    unawaited(_locations.close());
    super.dispose();
  }
}
