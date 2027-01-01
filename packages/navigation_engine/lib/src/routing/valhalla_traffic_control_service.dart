import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/send_request.dart';
import 'package:navigation_engine/src/traffic_control.dart';

/// Requests the traffic lights along a route from a
/// [Valhalla](https://valhalla.github.io/valhalla/api/map-matching/api-reference/)
/// server, which has no signs.
class ValhallaTrafficControlService {
  /// Creates the service for a server.
  const new({
    required this.url,
    required this.costing,
    this.headers = const {},
    this.timeout = const Duration(seconds: 20),
    this.client,
  });

  /// The address, such as `https://example.com/trace_attributes`.
  final Uri url;

  /// How the user travels, as for the route.
  final String costing;

  /// Further headers of each request, such as an API key.
  final Map<String, String> headers;

  /// How long to wait for the server.
  final Duration timeout;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// Requests the traffic lights along [route], which can also be from another
  /// service.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<List<TrafficControl>> requestTrafficControls(NavigationRoute route) =>
      sendRequest(
        // Without the content type of JSON, as in the service for routes.
        http.Request('POST', url)
          ..headers.addAll(headers)
          ..body = jsonEncode({
            'encoded_polyline': encodePolyline(route.geometry),
            'shape_match': 'walk_or_snap',
            'costing': costing,
            'filters': {
              'action': 'include',
              'attributes': [
                'shape',
                'edge.end_shape_index',
                'edge.traffic_signal',
                'node.traffic_signal',
              ],
            },
          }),
        client: client,
        timeout: timeout,
        read: (body) => _read(body, route),
      );

  static List<TrafficControl> _read(String body, NavigationRoute route) {
    if (jsonDecode(body) case {
      'shape': final String shape,
      'edges': final List<Object?> edges,
    }) {
      final points = decodePolyline(shape, 6);
      final controls = <TrafficControl>[];
      // The place on the route, and on the line that Valhalla found for it.
      var distance = 0.0;
      var index = 0;
      for (final edge in edges) {
        if (edge case {'end_shape_index': final int end}
            when end >= index && end < points.length) {
          final from = distance;
          for (; index < end; index++) {
            distance += points[index].distanceTo(points[index + 1]);
          }
          final hasLight = switch (edge) {
            {'traffic_signal': true} ||
            {'end_node': {'traffic_signal': true}} => true,
            _ => false,
          };
          if (!hasLight) continue;
          final match = route.match(
            points[end],
            from: from - 100,
            to: distance + 100,
            expected: distance,
            costPerMeter: 0.1,
          );
          if (match.distanceToRoute > 20) continue;
          distance = match.distance;
          controls.add(.new(type: .trafficLight, distance: distance));
        } else {
          throw const FormatException('An edge is not on the line');
        }
      }
      return controls;
    }
    throw const FormatException('There are no edges');
  }
}
