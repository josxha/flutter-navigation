import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/routing_service.dart';

/// Requests routes from an [OSRM](https://project-osrm.org/) server.
///
/// OSRM has no voice instructions and no speed limits. The engine writes the
/// other instructions from the maneuvers.
///
/// {@category Routing services}
class OsrmService extends RoutingService {
  /// Creates the service for a server.
  const new({
    required this.url,
    this.parameters = const {},
    super.headers,
    super.timeout,
    super.cache,
    super.client,
  });

  /// The address for routes up to the profile, such as
  /// `https://example.com/route/v1/driving`.
  ///
  /// Most servers ignore the profile, and have another address for each way to
  /// travel.
  final Uri url;

  /// Further parameters of the request, such as `exclude`. They replace those
  /// of this class.
  final Map<String, String> parameters;

  @override
  http.Request createRequest(
    List<RoutePoint> points, {
    required int? course,
    required int alternatives,
  }) {
    final coordinates = [
      for (final RoutePoint(:position) in points)
        '${position.lon},${position.lat}',
    ].join(';');
    final last = points.length - 1;
    final stops = [
      for (final (i, point) in points.indexed)
        if (i == 0 || i == last || point.isStop) i,
    ];
    return http.Request(
      'GET',
      url.replace(
        pathSegments: [
          ...url.pathSegments.where((segment) => segment.isNotEmpty),
          coordinates,
        ],
        queryParameters: {
          ...url.queryParameters,
          'steps': 'true',
          'overview': 'false',
          'geometries': 'polyline6',
          'annotations': 'duration',
          'alternatives': ?alternativesParameter(alternatives),
          if (course != null) 'bearings': '$course,60${';' * last}',
          if (stops.length < points.length) 'waypoints': stops.join(';'),
          ...parameters,
        },
      ),
    );
  }

  /// The parameter that asks for a number of [alternatives], or null to leave
  /// it out.
  @protected
  String? alternativesParameter(int alternatives) =>
      alternatives > 0 ? '$alternatives' : null;
}
