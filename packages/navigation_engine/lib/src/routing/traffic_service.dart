/// @docImport 'package:navigation_engine/src/routing/autobahn_traffic_service.dart';
library;

import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/http_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';

/// Adds the current traffic to a route, which can be from another service.
///
/// Use [AutobahnTrafficService], or extend this class for another service.
///
/// {@category Traffic and speed limits}
abstract class TrafficService extends HttpService {
  /// Sets what all services have in common.
  const new({
    super.headers,
    super.timeout,
    super.client,
  });

  /// Returns [route] with the traffic, the incidents and the delays, see
  /// [NavigationRoute.copyWith]. The route must have no traffic of this service
  /// yet, as delays would count twice.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<NavigationRoute> addTraffic(NavigationRoute route);
}
