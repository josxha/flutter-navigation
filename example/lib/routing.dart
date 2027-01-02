import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/trip_options.dart';

/// Spares the servers while the user tries the options.
final _cache = RouteCache(maxRequests: 50, maxAge: const Duration(hours: 1));

/// Browsers send their own.
const Map<String, String> _headers = {
  if (!kIsWeb)
    'User-Agent':
        'navigation_example (https://github.com/josxha/flutter-navigation)',
};

/// Creates the service for [options]. See the notice of [RoutingServer].
RoutingService createRouting(RouteOptions options) => switch (options.service) {
  .valhalla => ValhallaService(
    url: Uri.https('valhalla1.openstreetmap.de', '/route'),
    costing: options.mode.valhalla,
    language: options.language.tag,
    units: options.units,
    headers: _headers,
    cache: _cache,
  ),
  .osrm => OsrmService(
    url: Uri.https(
      'routing.openstreetmap.de',
      '/routed-${options.mode.osrm}/route/v1/driving',
    ),
    headers: _headers,
    cache: _cache,
  ),
};

/// Asks for the elevations of routes from any service.
final elevationService = ValhallaElevationService(
  url: Uri.https('valhalla1.openstreetmap.de', '/height'),
  headers: _headers,
);

/// Asks for the traffic lights along routes from any service.
ValhallaTrafficControlService createTrafficControlService(TravelMode mode) =>
    ValhallaTrafficControlService(
      url: Uri.https('valhalla1.openstreetmap.de', '/trace_attributes'),
      costing: mode.valhalla,
      headers: _headers,
    );

/// The route of [ExampleRoute.sanFrancisco] by car, an answer of Valhalla from
/// 2027-01-02, so that the app starts without a request.
Future<NavigationRoute> loadExampleRoute() async => NavigationRoute.parseOsrm(
  await rootBundle.loadString('assets/san_francisco.json'),
).first;
