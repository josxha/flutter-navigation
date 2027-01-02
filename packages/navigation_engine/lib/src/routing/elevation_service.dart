import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/elevation_profile.dart';
import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_exception.dart';
import 'package:navigation_engine/src/routing/send_request.dart';

/// Requests the elevations of a route.
///
/// Use [ValhallaElevationService], or extend this class for another service.
///
/// {@category Elevations}
abstract class ElevationService {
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

  /// Creates the request for the elevations of [points].
  @protected
  http.Request createRequest(List<GeoPoint> points);

  /// Reads the elevations in meters from the [body] of a response, in the order
  /// of the points. Null where the service has no data.
  ///
  /// Throw a [FormatException] if it is not valid.
  @protected
  List<double?> readElevations(String body);

  /// Requests the elevations of [route], one every 30 meters. On a long route,
  /// it is one for each of [maxPoints] parts.
  ///
  /// Returns null if the service has no data there. Throws a [RoutingException]
  /// if it sends an error or its response is not valid, a [TimeoutException],
  /// or an [http.ClientException] without a connection.
  Future<ElevationProfile?> requestProfile(
    NavigationRoute route, {
    int maxPoints = 500,
  }) {
    // The data of most services has about 30 meters between two values.
    final parts = (route.distance / 30).ceil().clamp(1, max(1, maxPoints));
    final points = [
      for (var i = 0; i <= parts; i++)
        route.positionAt(route.distance * i / parts),
    ];
    return sendRequest(
      createRequest(points)..headers.addAll(headers),
      client: client,
      timeout: timeout,
      read: (body) {
        final elevations = readElevations(body);
        if (elevations.length != points.length) {
          throw const FormatException('Not one elevation for each point');
        }
        final filled = _fillGaps(elevations);
        return filled == null
            ? null
            : ElevationProfile(distance: route.distance, elevations: filled);
      },
    );
  }

  /// Draws a straight line over the gaps.
  static List<double>? _fillGaps(List<double?> values) {
    final known = [
      for (final (i, value) in values.indexed)
        if (value != null) i,
    ];
    if (known.isEmpty) return null;
    var next = 0;
    return [
      for (final (i, value) in values.indexed)
        value ??
            () {
              while (next < known.length && known[next] < i) {
                next++;
              }
              final after = known[min(next, known.length - 1)];
              final before = known[max(next - 1, 0)];
              final (from, to) = (values[before]!, values[after]!);
              if (before >= after || i < before) return to;
              return from + (to - from) * (i - before) / (after - before);
            }(),
    ];
  }
}

/// Requests the elevations from a [Valhalla](https://valhalla.github.io/valhalla/api/elevation/api-reference/)
/// server.
///
/// {@category Elevations}
class ValhallaElevationService extends ElevationService {
  /// Creates the service for a server.
  const new({
    required this.url,
    super.headers,
    super.timeout,
    super.client,
  });

  /// The address for elevations, such as `https://example.com/height`.
  final Uri url;

  // Without the content type of JSON, as in the service for routes.
  @override
  http.Request createRequest(List<GeoPoint> points) =>
      http.Request('POST', url)
        ..body = jsonEncode({
          'shape': [
            for (final point in points) {'lat': point.lat, 'lon': point.lon},
          ],
        });

  @override
  List<double?> readElevations(String body) {
    if (jsonDecode(body) case {'height': final List<Object?> heights}
        when heights.every((height) => height is num?)) {
      return [for (final height in heights) (height as num?)?.toDouble()];
    }
    throw const FormatException('There are no elevations');
  }
}
