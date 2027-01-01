import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/trip_options.dart';

/// Requests a route over [points], or returns null if there is none. The user
/// moves in the direction [course], if it is known.
///
/// NOTICE: Volunteers of FOSSGIS run the servers for light use: on average 10
/// requests per minute over all users of an app, and at most one per second.
/// Commercial use is only allowed where routing is not an essential part, so
/// use your own server or a paid service in an app for navigation:
/// https://www.fossgis.de/arbeitsgruppen/osm-server/nutzungsbedingungen/
///
/// To spare the servers, the app keeps the latest routes until it closes.
Future<NavigationRoute?> requestRoute(
  List<GeoPoint> points,
  RouteOptions options, {
  double? course,
}) {
  final key = _keyOf(points, options, course);
  if (_cache[key] case final route?) return route;
  final route = switch (options.service) {
    .valhalla => _requestValhalla(points, options, course),
    .osrm => _requestOsrm(points, options.mode, course),
  };
  if (_cache.length == _maxCached) {
    unawaited(_cache.remove(_cache.keys.first));
  }
  _cache[key] = route;
  // Ask again after an error. The caller handles it.
  unawaited(
    route.then<void>(
      (_) {},
      onError: (Object _) {
        if (_cache[key] == route) unawaited(_cache.remove(key));
      },
    ),
  );
  return route;
}

/// Whether [requestRoute] has the answer without asking a server.
bool isRouteCached(List<GeoPoint> points, RouteOptions options) =>
    _cache.containsKey(_keyOf(points, options, null));

/// The answers of [requestRoute], also those on their way, oldest first.
final Map<String, Future<NavigationRoute?>> _cache = {};
const _maxCached = 50;

String _keyOf(
  List<GeoPoint> points,
  RouteOptions options,
  double? course,
) => [
  options.service.name,
  options.mode.name,
  if (options.service.hasVoice) options.language.name,
  // About a meter.
  for (final point in points)
    '${point.lat.toStringAsFixed(5)},${point.lon.toStringAsFixed(5)}',
  course?.round(),
].join(' ');

Future<NavigationRoute?> _requestValhalla(
  List<GeoPoint> points,
  RouteOptions options,
  double? course,
) async {
  // Plain text instead of JSON saves browsers a CORS preflight request.
  final response = await http.post(
    Uri.https('valhalla1.openstreetmap.de', '/route'),
    headers: _headers,
    body: jsonEncode({
      'locations': [
        for (final (index, point) in points.indexed)
          {
            'lat': point.lat,
            'lon': point.lon,
            // Don't ask a driver to turn around.
            if (index == 0 && course != null) 'heading': course.round() % 360,
          },
      ],
      'costing': options.mode.valhalla,
      'language': options.language.tag,
      'format': 'osrm',
      'shape_format': 'polyline6',
      'banner_instructions': true,
      'voice_instructions': true,
      'filters': {
        'action': 'include',
        'attributes': ['shape_attributes.speed_limit'],
      },
    }),
  );
  final body = _bodyOf(response);
  return body == null ? null : NavigationRoute.parseOsrm(body).first;
}

Future<NavigationRoute?> _requestOsrm(
  List<GeoPoint> points,
  TravelMode mode,
  double? course,
) async {
  final coordinates = [for (final p in points) '${p.lon},${p.lat}'].join(';');
  final response = await http.get(
    Uri.https(
      'routing.openstreetmap.de',
      '/routed-${mode.osrm}/route/v1/driving/$coordinates',
      {
        'steps': 'true',
        'overview': 'full',
        'geometries': 'polyline6',
        // Don't ask a driver to turn around.
        if (course != null)
          'bearings': '${course.round() % 360},60${';' * (points.length - 1)}',
      },
    ),
    headers: _headers,
  );
  final body = _bodyOf(response);
  return body == null ? null : NavigationRoute.parseOsrm(body).first;
}

/// Browsers send their own.
const Map<String, String> _headers = {
  if (!kIsWeb)
    'User-Agent':
        'navigation_example (https://github.com/josxha/flutter-navigation)',
};

/// The JSON of [response], or null if the service found no way, or no road
/// nearby, which it answers with status 400.
String? _bodyOf(http.Response response) => switch (response.statusCode) {
  200 => utf8.decode(response.bodyBytes),
  400 => null,
  final status => throw http.ClientException('Status $status'),
};

/// The route of [ExampleRoute.salzburg] by car, an answer of Valhalla from
/// 2027-01-01, so that the app starts without a request.
Future<NavigationRoute> loadExampleRoute() async => NavigationRoute.parseOsrm(
  await rootBundle.loadString('assets/salzburg.json'),
).first;
