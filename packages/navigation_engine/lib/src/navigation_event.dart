/// @docImport 'package:navigation_engine/src/navigation_controller.dart';
library;

import 'package:navigation_engine/src/gps_signal.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_alert.dart';

/// Something that happened during a trip, for
/// [NavigationController.onEvent].
///
/// {@category Navigation}
sealed class const NavigationEvent();

/// The user reached a waypoint before the destination.
///
/// {@category Navigation}
final class const WaypointReached({
  /// The waypoint. The route only passes through it if it is no
  /// [Waypoint.isStop].
  required final Waypoint waypoint,

  /// Its index in [NavigationRoute.waypoints].
  required final int index,
}) extends NavigationEvent;

/// The user reached the destination, and the trip is over.
///
/// {@category Navigation}
final class const DestinationReached() extends NavigationEvent;

/// The trip goes on with another route.
///
/// {@category Navigation}
final class const RouteChanged({
  /// The new route.
  required final NavigationRoute route,

  /// Why it changed.
  required final RouteChangeReason reason,
}) extends NavigationEvent;

/// Why the route changed.
///
/// {@category Navigation}
enum RouteChangeReason {
  /// The user left the route before.
  offRoute,

  /// The user chose an alternative, or drove along it.
  alternative,

  /// The app changed the waypoints.
  waypoints,

  /// The app replaced the route.
  replaced,
}

/// The GPS got better or worse.
///
/// {@category Navigation}
final class const GpsSignalChanged(
  /// How good it is now.
  final GpsSignal signal,
) extends NavigationEvent;

/// Something is ahead on the route.
///
/// It comes once for each alert, [NavigationController.alertDistance] before
/// it.
///
/// {@category Navigation}
final class const AlertAhead(
  /// What is ahead.
  final RouteAlert alert,
) extends NavigationEvent;
