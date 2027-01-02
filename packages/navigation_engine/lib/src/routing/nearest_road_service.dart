import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/osrm.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/send_request.dart';
import 'package:navigation_engine/src/routing/valhalla_service.dart';

/// The place on a road that is closest to another place.
///
/// {@category Routing services}
@immutable
class const NearestRoad({
  /// The place on the road.
  required final GeoPoint position,

  /// How far away the road is, in meters. It can be very far.
  required final double distance,

  /// The name of the road.
  final String? name,
});

/// Finds the road next to a place, for example to show its name, or to warn if
/// a stop is far away from all roads.
///
/// Use [OsrmNearestRoadService] or [ValhallaNearestRoadService], or extend this
/// class for another service.
///
/// {@category Routing services}
abstract class NearestRoadService {
  /// Sets what all services have in common.
  const new({
    this.headers = const {},
    this.timeout = const Duration(seconds: 20),
    this.client,
  });

  /// Further headers of each request, such as an API key.
  final Map<String, String> headers;

  /// How long to wait for the server.
  final Duration timeout;

  /// Sends the requests. Without it, each request has a client of its own.
  final http.Client? client;

  /// Creates the request for the road next to [position].
  @protected
  http.Request createRequest(GeoPoint position);

  /// Reads the road next to [position] from the [body] of a response, or null
  /// if there is none.
  ///
  /// Throw a [RoutingException] if it has an error instead, and a
  /// [FormatException] if it is not valid.
  @protected
  NearestRoad? readRoad(String body, GeoPoint position);

  /// Requests the road next to [position], or null if there is none.
  ///
  /// Throws a [RoutingException] if the service sends an error or its response
  /// is not valid, a [TimeoutException], or an [http.ClientException] without a
  /// connection.
  Future<NearestRoad?> findNearestRoad(GeoPoint position) async {
    try {
      return await sendRequest(
        createRequest(position)..headers.addAll(headers),
        client: client,
        timeout: timeout,
        read: (body) => readRoad(body, position),
      );
    } on RoutingException catch (error) {
      if (error.isNoRoute) return null;
      rethrow;
    }
  }
}

/// Finds roads with an [OSRM](https://project-osrm.org/) server.
///
/// {@category Routing services}
class OsrmNearestRoadService extends NearestRoadService {
  /// Creates the service for a server.
  const new({
    required this.url,
    super.headers,
    super.timeout,
    super.client,
  });

  /// The address up to the profile, such as
  /// `https://example.com/nearest/v1/driving`.
  final Uri url;

  @override
  http.Request createRequest(GeoPoint position) =>
      createOsrmRequest(url, [position], const {});

  @override
  NearestRoad? readRoad(String body, GeoPoint position) =>
      switch (readOsrmWaypoints(body)) {
        [(position: final place, :final name), ...] => NearestRoad(
          position: place,
          distance: position.distanceTo(place),
          name: name,
        ),
        _ => null,
      };
}

/// Finds roads with a [Valhalla](https://valhalla.github.io/valhalla/api/locate/api-reference/)
/// server.
///
/// {@category Routing services}
class ValhallaNearestRoadService extends NearestRoadService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.costing = 'auto',
    super.headers,
    super.timeout,
    super.client,
  });

  /// The address, such as `https://example.com/locate`.
  final Uri url;

  /// How the user travels, as for [ValhallaService.costing]. Roads that are not
  /// open for it are left out.
  final String costing;

  // Without the content type of JSON, as in the service for routes.
  @override
  http.Request createRequest(GeoPoint position) =>
      http.Request('POST', url)
        ..body = jsonEncode({
          'locations': [
            {'lat': position.lat, 'lon': position.lon},
          ],
          'costing': costing,
          // For the names.
          'verbose': true,
        });

  @override
  NearestRoad? readRoad(String body, GeoPoint position) {
    final json = jsonDecode(body);
    if (json case [{'edges': null || []}, ...]) return null;
    if (json case [{'edges': final List<Object?> edges}, ...]) {
      NearestRoad? nearest;
      for (final edge in edges) {
        if (edge case {
          'correlated_lat': final num lat,
          'correlated_lon': final num lon,
        }) {
          final place = GeoPoint(lat: lat.toDouble(), lon: lon.toDouble());
          final distance = position.distanceTo(place);
          if (distance >= (nearest?.distance ?? double.infinity)) continue;
          nearest = NearestRoad(
            position: place,
            distance: distance,
            name: switch (edge) {
              {'edge_info': {'names': [final String name, ...]}} => name,
              _ => null,
            },
          );
        } else {
          throw const FormatException('A road has no place');
        }
      }
      return nearest;
    }
    throw const FormatException('There are no roads');
  }
}
