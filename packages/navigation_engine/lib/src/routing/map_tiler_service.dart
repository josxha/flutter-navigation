import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/map_tiler.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/http_routing_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';

/// Requests routes from the
/// [Directions API](https://docs.maptiler.com/cloud/api/routing/) of MapTiler.
///
/// It sends no lanes, speed limits or voice instructions. The engine speaks the
/// instruction of each maneuver shortly before it.
///
/// {@category Routing services}
class MapTilerService extends HttpRoutingService {
  /// Creates the service with the API [key] of MapTiler.
  const new({
    required this.key,
    this.profile = 'car',
    this.language = 'en',
    this.options = const {},
    super.headers,
    super.timeout,
    super.cache,
    super.client,
  });

  /// The API key.
  final String key;

  /// How the user travels: `car`, `truck`, `bicycle` or `pedestrian`.
  final String profile;

  /// The language of the instructions, such as `en`.
  final String language;

  /// Further options of the request, such as `profileOptions`. They replace
  /// those of this class, except for `encodePoints` in `response`.
  final Map<String, Object?> options;

  @override
  http.Request createRequest(
    List<RoutePoint> points, {
    required int? course,
    required int alternatives,
  }) =>
      http.Request(
          'POST',
          Uri.https('api.maptiler.com', '/routing/v1/directions', {'key': key}),
        )
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          'profile': profile,
          'locations': [
            for (final (i, point) in points.indexed)
              {
                'lon': point.position.lon,
                'lat': point.position.lat,
                if (i == 0) 'heading': ?course,
                if (!point.isStop) 'waypoint': false,
              },
          ],
          ...options,
          'response': {
            'language': language,
            if (alternatives > 0) 'alternates': alternatives.clamp(1, 3),
            ...?options['response'] as Map<String, Object?>?,
            // The documentation has two orders for the encoded coordinates.
            'encodePoints': false,
          },
        });

  @override
  List<NavigationRoute> readRoutes(String body, List<RoutePoint> points) =>
      readMapTilerResponse(body, points);

  @override
  RoutingException readError(int statusCode, String body) {
    final error = super.readError(statusCode, body);
    return RoutingException(
      error.message,
      switch (error.code) {
        'MT_PATH_NOT_FOUND' ||
        'MT_UNCONNECTED_REGIONS' ||
        'MT_LOCATION_UNREACHABLE' => 'NoRoute',
        'MT_NO_SUITABLE_EDGES' => 'NoSegment',
        final code => code,
      },
      statusCode,
    );
  }
}
