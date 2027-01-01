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
    this.maxRequestDistance = 190000,
    this.client,
  }) : assert(maxRequestDistance > 0, 'There would be no requests');

  /// The address, such as `https://example.com/trace_attributes`.
  final Uri url;

  /// How the user travels, as for the route.
  final String costing;

  /// Further headers of each request, such as an API key.
  final Map<String, String> headers;

  /// How long to wait for the server, for each request.
  final Duration timeout;

  /// How many meters of a route to send at once. A longer route needs several
  /// requests, one after the other. Valhalla allows 200 km by default.
  final double maxRequestDistance;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// How close the lights of one junction are to each other, in meters.
  static const _junctionSize = 30;

  /// Requests the traffic lights along [route], which can also be from another
  /// service. The several lights of one junction count as one, at the first of
  /// them.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<List<TrafficControl>> requestTrafficControls(
    NavigationRoute route,
  ) async {
    final distances = <double>[];
    final last = route.geometry.length - 1;
    for (var start = 0; start < last;) {
      var end = start + 1;
      while (end < last &&
          route.distanceAt(end + 1) - route.distanceAt(start) <=
              maxRequestDistance) {
        end++;
      }
      distances.addAll(await _request(route, start, end));
      start = end;
    }
    distances.sort();
    var previous = double.negativeInfinity;
    final controls = <TrafficControl>[];
    for (final distance in distances) {
      if (distance - previous > _junctionSize) {
        controls.add(.new(type: .trafficLight, distance: distance));
      }
      previous = distance;
    }
    return controls;
  }

  /// Requests the lights between two points of [route].
  Future<List<double>> _request(NavigationRoute route, int start, int end) =>
      sendRequest(
        // Without the content type of JSON, as in the service for routes.
        http.Request('POST', url)
          ..headers.addAll(headers)
          ..body = jsonEncode({
            'encoded_polyline': encodePolyline(
              route.geometry.sublist(start, end + 1),
            ),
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
        read: (body) => _read(body, route, route.distanceAt(start)),
      );

  /// Returns how far each light is from the start of [route], for a line that
  /// starts after [startDistance].
  static List<double> _read(
    String body,
    NavigationRoute route,
    double startDistance,
  ) {
    if (jsonDecode(body) case {
      'shape': final String shape,
      'edges': final List<Object?> edges,
    }) {
      final points = decodePolyline(shape, 6);
      final distances = <double>[];
      // The place on the route, and on the line that Valhalla found for it.
      var distance = startDistance;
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
          distances.add(distance);
        } else {
          throw const FormatException('An edge is not on the line');
        }
      }
      return distances;
    }
    throw const FormatException('There are no edges');
  }
}
