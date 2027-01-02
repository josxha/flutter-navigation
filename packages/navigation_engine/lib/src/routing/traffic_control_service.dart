import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/send_request.dart';
import 'package:navigation_engine/src/traffic_control.dart';

/// Requests the traffic lights and signs along a route, which can be from
/// another service.
///
/// Use [ValhallaTrafficControlService], or extend this class for another
/// service.
///
/// {@category Traffic and speed limits}
abstract class TrafficControlService {
  /// Sets what all services have in common.
  const new({
    this.headers = const {},
    this.timeout = const Duration(seconds: 20),
    this.maxRequestDistance = double.infinity,
    this.client,
  }) : assert(maxRequestDistance > 0, 'There would be no requests');

  /// Further headers of each request, such as an API key.
  final Map<String, String> headers;

  /// How long to wait for the server, for each request.
  final Duration timeout;

  /// How many meters of a route to send at once. A longer route needs several
  /// requests, one after the other.
  final double maxRequestDistance;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// How close the parts of one junction are to each other, in meters.
  static const _junctionSize = 30;

  /// Creates the request for the surroundings of [line], which is the route or
  /// a part of it.
  @protected
  http.Request createRequest(List<GeoPoint> line);

  /// Reads what is on [route] from the [body] of a response, in any order. The
  /// line of the request starts [startDistance] meters after the start of the
  /// route.
  ///
  /// [NavigationRoute.distanceOf] finds the place of a coordinate. Throw a
  /// [FormatException] if the response is not valid.
  @protected
  List<TrafficControl> readTrafficControls(
    String body,
    NavigationRoute route, {
    required double startDistance,
  });

  /// Requests the traffic lights and signs along [route], in order. Several of
  /// the same type at one junction count as one, at the first of them.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<List<TrafficControl>> requestTrafficControls(
    NavigationRoute route,
  ) async {
    final found = <TrafficControl>[];
    final last = route.geometry.length - 1;
    for (var start = 0; start < last;) {
      final startDistance = route.distanceAt(start);
      var end = start + 1;
      while (end < last &&
          route.distanceAt(end + 1) - startDistance <= maxRequestDistance) {
        end++;
      }
      found.addAll(
        await sendRequest(
          createRequest(route.geometry.sublist(start, end + 1))
            ..headers.addAll(headers),
          client: client,
          timeout: timeout,
          read: (body) =>
              readTrafficControls(body, route, startDistance: startDistance),
        ),
      );
      start = end;
    }
    found.sort((a, b) => a.distance.compareTo(b.distance));
    final previous = <TrafficControlType, double>{};
    final controls = <TrafficControl>[];
    for (final control in found) {
      final TrafficControl(:type, :distance) = control;
      if (distance - (previous[type] ?? double.negativeInfinity) >
          _junctionSize) {
        controls.add(control);
      }
      previous[type] = distance;
    }
    return controls;
  }
}

/// Requests the traffic lights from a
/// [Valhalla](https://valhalla.github.io/valhalla/api/map-matching/api-reference/)
/// server, which has no signs.
///
/// {@category Traffic and speed limits}
class ValhallaTrafficControlService extends TrafficControlService {
  /// Creates the service for a server. Valhalla allows 200 km for each request
  /// by default.
  const new({
    required this.url,
    required this.costing,
    super.headers,
    super.timeout,
    super.maxRequestDistance = 190000,
    super.client,
  });

  /// The address, such as `https://example.com/trace_attributes`.
  final Uri url;

  /// How the user travels, as for the route.
  final String costing;

  // Without the content type of JSON, as in the service for routes.
  @override
  http.Request createRequest(List<GeoPoint> line) =>
      http.Request('POST', url)
        ..body = jsonEncode({
          'encoded_polyline': encodePolyline(line),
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
        });

  @override
  List<TrafficControl> readTrafficControls(
    String body,
    NavigationRoute route, {
    required double startDistance,
  }) {
    if (jsonDecode(body) case {
      'shape': final String shape,
      'edges': final List<Object?> edges,
    }) {
      final points = decodePolyline(shape, 6);
      final controls = <TrafficControl>[];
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
