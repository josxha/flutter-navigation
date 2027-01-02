import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/http_routing_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';

/// Requests routes from the navigation API of
/// [GraphHopper](https://www.graphhopper.com/).
///
/// This class asks for the instructions of a stop at every point, also where
/// [RoutePoint.isStop] is false.
///
/// {@category Routing services}
class GraphHopperService extends HttpRoutingService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.profile = 'car',
    this.language = 'en',
    this.units = .metric,
    this.sendsCourse = true,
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

  /// Whether to ask for a route that starts in the direction of the user. The
  /// free plan of GraphHopper doesn't allow that, so turn it off there.
  final bool sendsCourse;

  /// Further options of the request, such as `custom_model`. They replace those
  /// of this class.
  final Map<String, Object?> options;

  @override
  http.Request createRequest(
    List<RoutePoint> points, {
    required int? course,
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
      'voice_units': units.isImperial ? 'imperial' : 'metric',
      'type': 'mapbox',
      if (sendsCourse && course != null) ...{
        'headings': [course],
        // The fast mode has no directions.
        'ch.disable': true,
      },
      if (alternatives > 0) ...{
        'algorithm': 'alternative_route',
        'alternative_route.max_paths': alternatives + 1,
      },
      ...options,
    });

  @override
  RoutingException readError(int statusCode, String body) {
    final error = super.readError(statusCode, body);
    // The code is the same for every error, so only the text tells them apart.
    final code = switch (error.message) {
      final text when text.startsWith('Connection between locations') =>
        'NoRoute',
      final text when text.startsWith('Cannot find point') => 'NoSegment',
      _ => error.code,
    };
    return RoutingException(error.message, code, statusCode);
  }
}
