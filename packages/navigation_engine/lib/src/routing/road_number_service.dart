import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/autobahn_traffic_service.dart';
import 'package:navigation_engine/src/routing/http_service.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';

/// Requests the names and numbers of all roads along a route, which can be from
/// another service, from a
/// [Valhalla](https://valhalla.github.io/valhalla/api/map-matching/api-reference/)
/// server.
///
/// The steps of a route can miss some: if the road goes straight on with
/// another number, Valhalla only sends the first one. Pass [requestRoadNumbers]
/// to an [AutobahnTrafficService] for the traffic on all of them.
///
/// {@category Traffic and speed limits}
class ValhallaRoadNumberService extends HttpService {
  /// Creates the service for a server.
  const new({
    required this.url,
    required this.costing,
    this.maxRequestDistance = 190000,
    super.headers,
    super.timeout,
    super.client,
  }) : assert(maxRequestDistance > 0, 'There would be no requests');

  /// The address, such as `https://example.com/trace_attributes`.
  final Uri url;

  /// How the user travels, as for the route.
  final String costing;

  /// How many meters of a route to send at once. Valhalla allows 200 km by
  /// default.
  final double maxRequestDistance;

  /// Requests the roads along [route], such as `{A 2, E 34, Ruhrstraße}`.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<Set<String>> requestRoadNumbers(NavigationRoute route) async => {
    for (final (start, end) in route.partsOf(maxRequestDistance))
      ...await send(
        // Without the content type of JSON, as in the service for routes.
        http.Request('POST', url)
          ..body = jsonEncode({
            'encoded_polyline': encodePolyline(
              route.geometry.sublist(start, end + 1),
            ),
            'shape_match': 'walk_or_snap',
            'costing': costing,
            'filters': {
              'action': 'include',
              'attributes': ['edge.names'],
            },
          }),
        _readNames,
      ),
  };

  static Set<String> _readNames(String body) {
    if (jsonDecode(body) case {'edges': final List<Object?> edges}) {
      return {
        for (final edge in edges)
          if (edge case {'names': final List<Object?> names})
            ...names.whereType<String>(),
      };
    }
    throw const FormatException('There are no edges');
  }
}
