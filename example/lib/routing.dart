import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/trip_options.dart';

/// Spares the servers while the user tries the options.
final _cache = RouteCache(maxRequests: 50, maxAge: const Duration(hours: 1));

/// Leaves time for the backup, as the controller waits 30 seconds.
const _timeout = Duration(seconds: 10);

/// Browsers send their own.
const Map<String, String> _headers = {
  if (!kIsWeb)
    'User-Agent':
        'navigation_example (https://github.com/josxha/flutter-navigation)',
};

/// For all requests to `valhalla1.openstreetmap.de`.
final _valhallaClient = _PatientClient();

/// For all requests to `routing.openstreetmap.de`.
final _osrmClient = _PatientClient();

/// Sends one request per second, as the public servers ask for.
class _PatientClient extends http.BaseClient {
  final _client = http.Client();
  Future<void> _turn = .value();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final turn = _turn;
    _turn = turn.then((_) => Future.delayed(const Duration(seconds: 1)));
    await turn;
    return _client.send(request);
  }
}

final _routing = <RouteOptions, RoutingService>{};

/// The service for [options], with the other ones as a backup. See the notice
/// of [RoutingServer]. It is always the same one, as it remembers which server
/// failed.
RoutingService routingFor(RouteOptions options) =>
    _routing[options] ??= _createRouting(options);

RoutingService _createRouting(RouteOptions options) => BackupRoutingService([
  _createService(options.service, options),
  for (final server in RoutingServer.values)
    if (server != options.service) _createService(server, options),
]);

RoutingService _createService(RoutingServer server, RouteOptions options) =>
    switch (server) {
      .valhalla => ValhallaService(
        url: Uri.https('valhalla1.openstreetmap.de', '/route'),
        costing: options.mode.valhalla,
        language: options.language.tag,
        units: options.units,
        headers: _headers,
        timeout: _timeout,
        cache: _cache,
        client: _valhallaClient,
      ),
      .osrm => OsrmService(
        url: Uri.https(
          'routing.openstreetmap.de',
          '/routed-${options.mode.osrm}/route/v1/driving',
        ),
        headers: _headers,
        timeout: _timeout,
        cache: _cache,
        client: _osrmClient,
      ),
    };

/// Asks for the elevations of routes from any service.
final elevationService = ValhallaElevationService(
  url: Uri.https('valhalla1.openstreetmap.de', '/height'),
  headers: _headers,
  client: _valhallaClient,
);

/// Asks for the traffic lights along routes from any service.
ValhallaTrafficControlService createTrafficControlService(TravelMode mode) =>
    ValhallaTrafficControlService(
      url: Uri.https('valhalla1.openstreetmap.de', '/trace_attributes'),
      costing: mode.valhalla,
      headers: _headers,
      client: _valhallaClient,
    );

final _roadNumberService = ValhallaRoadNumberService(
  url: Uri.https('valhalla1.openstreetmap.de', '/trace_attributes'),
  costing: 'auto',
  headers: _headers,
  client: _valhallaClient,
);

/// Asks for all roads along a route, if its steps can miss some.
Future<Set<String>> requestRoadNumbers(NavigationRoute route) async {
  // OSRM has a step for each number. It sends no voice instructions.
  final isOsrm = route.steps.every((step) => step.spokenInstructions.isEmpty);
  return isOsrm ? const {} : _roadNumberService.requestRoadNumbers(route);
}

/// The routes of [ExampleRoute.sanFrancisco] by car, an answer of Valhalla from
/// 2027-01-02, so that the app starts without a request.
Future<List<NavigationRoute>> loadExampleRoutes() async =>
    NavigationRoute.parseOsrm(
      await rootBundle.loadString('assets/san_francisco.json'),
    );
