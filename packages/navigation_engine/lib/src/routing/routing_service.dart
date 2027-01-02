import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/http_routing_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';

/// Finds routes.
///
/// Use one of the classes for a known service, extend [HttpRoutingService] for
/// another server, or this class for anything else:
///
/// ```dart
/// final routing = ValhallaService(url: Uri.parse('https://example.com/route'));
///
/// final routes = await routing.requestRoutes([
///   const RoutePoint(position: GeoPoint(lat: 47.81, lon: 13.05)),
///   const RoutePoint(position: GeoPoint(lat: 47.79, lon: 13.05)),
/// ]);
///
/// final controller = NavigationController(requestRoute: routing.reroute);
/// ```
///
/// {@category Routing services}
abstract class RoutingService {
  /// Allows subclasses to be constant.
  const new();

  /// Requests the routes over [points], with the best one first. The first
  /// point is the start, and the last one the destination.
  ///
  /// With the [course] of the user, in degrees clockwise from north, the route
  /// starts in that direction. [alternatives] is how many routes to ask for
  /// besides the best one. The service can return fewer, and returns none with
  /// more than two points.
  ///
  /// Throws a [RoutingException] if the service finds no route or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<List<NavigationRoute>> requestRoutes(
    List<RoutePoint> points, {
    double? course,
    int alternatives = 0,
  });

  /// Whether [requestRoutes] has the answer already, without a request.
  bool isCached(
    List<RoutePoint> points, {
    double? course,
    int alternatives = 0,
  }) => false;

  /// Requests routes from the location [from] over the [waypoints] that are
  /// left, with the best one first. The list is empty if the service finds
  /// none.
  ///
  /// Pass it as the `requestRoute` of a `NavigationController`. It doesn't use
  /// a cache. [alternatives] is the same as in [requestRoutes].
  Future<List<NavigationRoute>> reroute(
    DeviceLocation from,
    List<RoutePoint> waypoints, {
    int alternatives = 0,
  });
}
