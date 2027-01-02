import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/route_cache.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/routing_service.dart';
import 'package:navigation_engine/src/routing/send_request.dart';

/// Requests routes from a server over HTTP.
///
/// Extend it for a service that has no class yet.
///
/// {@category Routing services}
abstract class HttpRoutingService extends RoutingService {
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
  RoutingException readError(int statusCode, String body) =>
      readJsonError(statusCode, body);

  @override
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

  @override
  bool isCached(
    List<RoutePoint> points, {
    double? course,
    int alternatives = 0,
  }) =>
      cache?.contains(
        _keyOf(_request(points, course, alternatives), points),
      ) ??
      false;

  @override
  Future<List<NavigationRoute>> reroute(
    DeviceLocation from,
    List<RoutePoint> waypoints, {
    int alternatives = 0,
  }) async {
    // The GPS only knows the direction of a user who moves.
    final isMoving = (from.knownSpeed ?? _movingSpeed) >= _movingSpeed;
    final points = [RoutePoint(position: from.position), ...waypoints];
    try {
      final request = _request(
        points,
        isMoving ? from.course : null,
        alternatives,
      );
      return await _send(request, points);
    } on RoutingException catch (error) {
      if (error.isNoRoute) return const [];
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
  ) => sendRequest(
    request,
    client: client,
    timeout: timeout,
    readError: readError,
    read: (body) {
      final routes = readRoutes(body, points);
      if (routes.isEmpty) {
        throw const RoutingException(
          'The service returned no route',
          'NoRoute',
        );
      }
      return List.unmodifiable(routes);
    },
  );
}
