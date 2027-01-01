import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_service.dart';

/// Requests routes from the navigation API of
/// [GraphHopper](https://www.graphhopper.com/).
///
/// It makes a stop at every point, also where [RoutePoint.isStop] is false.
class GraphHopperService extends RoutingService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.profile = 'car',
    this.language = 'en',
    this.units = .metric,
    this.options = const {},
    super.headers,
    super.timeout,
    super.cache,
    super.client,
  });

  /// The address for navigation, such as
  /// `https://graphhopper.com/api/1/navigate/?key=YOUR_KEY`.
  final Uri url;

  /// How the user travels, such as `car`, `bike` or `foot`.
  final String profile;

  /// The language of the instructions, such as `en`.
  final String language;

  /// The units of the distances in voice instructions.
  final DistanceUnits units;

  /// Further options of the request, such as `custom_model`. They replace those
  /// of this class.
  final Map<String, Object?> options;

  @override
  http.Request createRequest(
    List<RoutePoint> points, {
    required double? course,
    required int alternatives,
  }) => http.Request('POST', url)
    ..headers['Content-Type'] = 'application/json'
    ..body = jsonEncode({
      'points': [
        for (final RoutePoint(:position) in points)
          [position.lon, position.lat],
      ],
      'profile': profile,
      'locale': language,
      'voice_units': units.name,
      'type': 'mapbox',
      if (course != null) ...{
        'headings': [course.round() % 360],
        // The fast mode has no directions.
        'ch.disable': true,
      },
      if (alternatives > 0) ...{
        'algorithm': 'alternative_route',
        'alternative_route.max_paths': alternatives + 1,
      },
      ...options,
    });
}
