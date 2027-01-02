import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/osrm_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/send_request.dart';
import 'package:navigation_engine/src/routing/valhalla_service.dart';

/// A route over stops in their best order.
///
/// {@category Routing services}
@immutable
class const OrderedRoute({
  /// The route over the stops in this order.
  required final NavigationRoute route,

  /// The places of the stops in the list of the request, in the order of the
  /// route. With `[0, 2, 1, 3]`, the third one comes before the second one.
  required final List<int> order,
});

/// Finds the best order of the stops between a start and a destination.
///
/// Use [OsrmStopOrderService] or [ValhallaStopOrderService], or extend this
/// class for another service.
///
/// {@category Routing services}
abstract class StopOrderService {
  /// Sets what all services have in common.
  const new({
    this.headers = const {},
    this.timeout = const Duration(seconds: 20),
    this.client,
  });

  /// Further headers of each request, such as an API key.
  final Map<String, String> headers;

  /// How long to wait for the server.
  final Duration timeout;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// Creates the request for a route from the first of the [points] to the last
  /// one, and over the others in any order.
  @protected
  http.Request createRequest(List<RoutePoint> points);

  /// Reads the route over [points] from the [body] of a response.
  ///
  /// Throw a [RoutingException] if it has an error instead, and a
  /// [FormatException] if it is not valid.
  @protected
  OrderedRoute readRoute(String body, List<RoutePoint> points);

  /// Requests the fastest route that starts at the first of the [points], ends
  /// at the last one, and visits the others in any order. For a round trip, use
  /// the same place for both ends.
  ///
  /// Throws a [RoutingException] if the service finds no route or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<OrderedRoute> requestBestOrder(List<RoutePoint> points) async {
    if (points.length < 2) {
      throw ArgumentError.value(points, 'points', 'needs two points');
    }
    return sendRequest(
      createRequest(points)..headers.addAll(headers),
      client: client,
      timeout: timeout,
      read: (body) => readRoute(body, points),
    );
  }
}

/// Orders stops with the `trip` service of an
/// [OSRM](https://project-osrm.org/) server.
///
/// {@category Routing services}
class OsrmStopOrderService extends StopOrderService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.parameters = const {},
    super.headers,
    super.timeout,
    super.client,
  });

  /// The address up to the profile, such as
  /// `https://example.com/trip/v1/driving`.
  final Uri url;

  /// Further parameters of the request, as in [OsrmService.parameters].
  final Map<String, String> parameters;

  @override
  http.Request createRequest(List<RoutePoint> points) => createOsrmRequest(
    url,
    [for (final point in points) point.position],
    {
      ...osrmRouteParameters,
      'source': 'first',
      'destination': 'last',
      'roundtrip': 'false',
      ...parameters,
    },
  );

  @override
  OrderedRoute readRoute(String body, List<RoutePoint> points) =>
      readOsrmTrip(body, 'trips', points.length);
}

/// Orders stops with the `optimized_route` service of a
/// [Valhalla](https://valhalla.github.io/valhalla/api/optimized/api-reference/)
/// server.
///
/// {@category Routing services}
class ValhallaStopOrderService extends StopOrderService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.costing = 'auto',
    this.language = 'en-US',
    this.units = .metric,
    this.options = const {},
    super.headers,
    super.timeout,
    super.client,
  });

  /// The address, such as `https://example.com/optimized_route`.
  final Uri url;

  /// How the user travels, as in [ValhallaService.costing].
  final String costing;

  /// The language of the instructions, such as `en-US`.
  final String language;

  /// The units of the distances in voice instructions.
  final DistanceUnits units;

  /// Further options of the request, as in [ValhallaService.options].
  final Map<String, Object?> options;

  // Without the content type of JSON, as in the service for routes.
  @override
  http.Request createRequest(List<RoutePoint> points) =>
      http.Request('POST', url)
        ..body = jsonEncode({
          'locations': [
            for (final RoutePoint(:position) in points)
              {'lat': position.lat, 'lon': position.lon},
          ],
          'costing': costing,
          ...valhallaRouteOptions(language, units),
          ...options,
        });

  @override
  OrderedRoute readRoute(String body, List<RoutePoint> points) =>
      readOsrmTrip(body, 'routes', points.length);
}
