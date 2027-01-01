import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_service.dart';

/// Requests routes from a [Valhalla](https://valhalla.github.io/valhalla/)
/// server.
class ValhallaService extends RoutingService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.costing = 'auto',
    this.language = 'en-US',
    this.units = .metric,
    this.options = const {},
    super.headers,
    super.timeout,
    super.cache,
    super.client,
  });

  /// The address for routes, such as `https://example.com/route`, with an API
  /// key if the server needs one there.
  final Uri url;

  /// How the user travels, such as `auto`, `bicycle` or `pedestrian`.
  final String costing;

  /// The language of the instructions, such as `en-US`.
  final String language;

  /// The units of the distances in voice instructions.
  final DistanceUnits units;

  /// Further options of the request, such as `costing_options`. They replace
  /// those of this class.
  final Map<String, Object?> options;

  @override
  http.Request createRequest(
    List<RoutePoint> points, {
    required int? course,
    required int alternatives,
  }) => http.Request('POST', url)
    // Without the content type of JSON, for which browsers first ask for
    // permission. Valhalla doesn't answer that.
    ..body = jsonEncode({
      'locations': [
        for (final (i, point) in points.indexed)
          {
            'lat': point.position.lat,
            'lon': point.position.lon,
            if (!point.isStop) 'type': 'via',
            if (i == 0 && course != null) 'heading': course,
          },
      ],
      'costing': costing,
      'language': language,
      'units': switch (units) {
        .metric => 'kilometers',
        .imperial => 'miles',
      },
      if (alternatives > 0) 'alternates': alternatives,
      'format': 'osrm',
      'shape_format': 'polyline6',
      'banner_instructions': true,
      'voice_instructions': true,
      'filters': {
        'action': 'include',
        'attributes': ['shape_attributes.speed_limit', 'shape_attributes.time'],
      },
      ...options,
    });
}
