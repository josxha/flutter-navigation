/// @docImport 'package:navigation_engine/src/routing/autobahn_traffic_service.dart';
library;

import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';

/// Adds the current traffic to a route, which can be from another service.
///
/// Use [AutobahnTrafficService], or extend this class for another service.
///
/// {@category Traffic and speed limits}
abstract class TrafficService {
  /// Sets what all services have in common.
  const new({
    this.headers = const {},
    this.timeout = const Duration(seconds: 20),
    this.client,
  });

  /// Further headers of each request, such as an API key.
  final Map<String, String> headers;

  /// How long to wait for the server, for each request.
  final Duration timeout;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// Returns [route] with the traffic, the incidents and the delays, see
  /// [NavigationRoute.copyWith]. The route must have no traffic of this service
  /// yet, as delays would count twice.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<NavigationRoute> addTraffic(NavigationRoute route);
}
