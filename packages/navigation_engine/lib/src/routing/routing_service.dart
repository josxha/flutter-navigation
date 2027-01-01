import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/route_cache.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';

/// Requests routes from a server.
///
/// Use one of the classes for a known service, or extend this one for another
/// service:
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
abstract class RoutingService {
  /// Sets what all services have in common.
  const new({
    this.headers = const {},
    this.timeout = const Duration(seconds: 20),
    this.cache,
    this.client,
  });

  /// Further headers of each request, such as an API key. Browsers set the
  /// `User-Agent` themselves.
  final Map<String, String> headers;

  /// How long to wait for the server.
  final Duration timeout;

  /// Keeps the routes for the same request to come again, or null to always ask
  /// the server.
  final RouteCache? cache;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// Creates the request for routes over [points].
  ///
  /// The user moves in the direction [course], from 0 to 359 degrees clockwise
  /// from north, or null if it is unknown.
  /// [alternatives] is how many routes to ask for besides the best one.
  @protected
  http.Request createRequest(
    List<RoutePoint> points, {
    required int? course,
    required int alternatives,
  });

  /// Reads the routes over [points] from the [body] of a response.
  ///
  /// Throw a [RoutingException] if it has an error instead, and a
  /// [FormatException] if it is not valid.
  @protected
  List<NavigationRoute> readRoutes(String body, List<RoutePoint> points) =>
      NavigationRoute.parseOsrm(body, points: points);

  /// Reads the error from the [body] of a response with another [statusCode]
  /// than 200.
  @protected
  RoutingException readError(int statusCode, String body) {
    Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException catch (_) {
      // For example the HTML page of a proxy.
    }
    final fields = json is Map<String, Object?>
        ? json
        : const <String, Object?>{};
    return RoutingException(
      '${fields['message'] ?? fields['error'] ?? 'Status $statusCode'}',
      switch (fields['code'] ?? fields['error_code']) {
        null => null,
        final code => '$code',
      },
      statusCode,
    );
  }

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
  }) {
    final request = _request(points, course, alternatives);
    final cache = this.cache;
    return cache == null
        ? _send(request, points)
        : cache.get(_keyOf(request, points), () => _send(request, points));
  }

  /// Whether [requestRoutes] has the answer in its [cache].
  bool isCached(
    List<RoutePoint> points, {
    double? course,
    int alternatives = 0,
  }) =>
      cache?.contains(
        _keyOf(_request(points, course, alternatives), points),
      ) ??
      false;

  /// Requests the best route from the location [from] over the [waypoints] that
  /// are left, or returns null if the service finds none. Pass it as the
  /// `requestRoute` of a `NavigationController`. It doesn't use the [cache].
  Future<NavigationRoute?> reroute(
    DeviceLocation from,
    List<Waypoint> waypoints,
  ) async {
    // The GPS only knows the direction of a user who moves.
    final isMoving = (from.knownSpeed ?? _movingSpeed) >= _movingSpeed;
    final points = [RoutePoint(position: from.position), ...waypoints];
    try {
      final request = _request(points, isMoving ? from.course : null, 0);
      return (await _send(request, points)).first;
    } on RoutingException catch (error) {
      if (error.isNoRoute) return null;
      rethrow;
    }
  }

  static const _movingSpeed = 2.0;

  http.Request _request(
    List<RoutePoint> points,
    double? course,
    int alternatives,
  ) {
    if (points.length < 2) {
      throw ArgumentError.value(points, 'points', 'needs two points');
    }
    final request = createRequest(
      points,
      course: switch (knownValue(course)) {
        null => null,
        final course => course.round() % 360,
      },
      // No service has them for more points.
      alternatives: points.length == 2 ? alternatives : 0,
    );
    return request..headers.addAll(headers);
  }

  /// The request, and which points are stops, as not every service gets that.
  static String _keyOf(http.Request request, List<RoutePoint> points) =>
      jsonEncode([
        request.method,
        '${request.url}',
        request.headers,
        request.body,
        for (final point in points) point.isStop,
      ]);

  Future<List<NavigationRoute>> _send(
    http.Request request,
    List<RoutePoint> points,
  ) async {
    final client = this.client ?? http.Client();
    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      if (response.statusCode != 200) {
        throw readError(response.statusCode, body);
      }
      final routes = readRoutes(body, points);
      if (routes.isEmpty) {
        throw const RoutingException(
          'The service returned no route',
          'NoRoute',
        );
      }
      return List.unmodifiable(routes);
    } on FormatException catch (error) {
      throw RoutingException('The response is not valid: ${error.message}');
    } finally {
      if (this.client == null) client.close();
    }
  }
}
