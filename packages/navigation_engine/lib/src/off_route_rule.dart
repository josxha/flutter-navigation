/// @docImport 'package:navigation_engine/src/trip_state.dart';
library;

import 'package:navigation_engine/src/device_location.dart';

/// Decides when the user is off the route.
///
/// By default, this depends on the distance. Extend this class and override
/// [isOffRoute] for a rule of your own.
///
/// {@category Navigation}
class const OffRouteRule({
  /// How far the user can be from the route, in meters.
  final double maxDistance = 50,

  /// How accurate a location must be to change anything, in meters.
  final double minAccuracy = 15,

  /// How far the user can go against the direction of the route, in meters.
  /// After that, they are off the route too, see [TripState.isWrongWay]. Null
  /// to ignore the direction.
  final double? maxWrongWay = 50,
}) {
  /// Whether the user is off the route at [location], which is
  /// [distanceToRoute] meters away from it.
  ///
  /// [wasOffRoute] is the result for the location before. The engine can ask
  /// several times for one location, with the distance to different parts of
  /// the route.
  bool isOffRoute(
    DeviceLocation location, {
    required double distanceToRoute,
    required bool wasOffRoute,
  }) => location.accuracy > minAccuracy
      ? wasOffRoute
      : distanceToRoute > maxDistance;
}
