import 'package:http/http.dart' as http;
import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/routing/osrm_service.dart';

/// Requests routes from the
/// [Directions API](https://docs.mapbox.com/api/navigation/directions/) of
/// Mapbox.
///
/// It has no cache, as the terms of Mapbox don't allow to store the routes.
class MapboxService extends OsrmService {
  /// Creates the service with an [accessToken] of Mapbox.
  ///
  /// The [profile] is how the user travels: `driving-traffic`, `driving`,
  /// `cycling` or `walking`. The [language] of the instructions is a code such
  /// as `en`, and [units] are those of the distances in voice instructions.
  ///
  /// The [parameters] are further ones of the request, such as `exclude`. They
  /// replace those of this class.
  new({
    required String accessToken,
    String profile = 'driving-traffic',
    String language = 'en',
    DistanceUnits units = .metric,
    Map<String, String> parameters = const {},
    super.headers,
    super.timeout,
    super.client,
  }) : super(
         url: Uri.https('api.mapbox.com', '/directions/v5/mapbox/$profile', {
           'access_token': accessToken,
         }),
         parameters: {
           // Mapbox sends the annotations only with the whole line.
           'overview': 'full',
           'annotations': [
             'duration',
             if (profile.startsWith('driving')) 'maxspeed',
           ].join(','),
           'language': language,
           'banner_instructions': 'true',
           'voice_instructions': 'true',
           'voice_units': units.name,
           ...parameters,
         },
       );

  @override
  http.Request createRequest(
    List<RoutePoint> points, {
    required int? course,
    required int alternatives,
  }) {
    final request = super.createRequest(
      points,
      course: course,
      alternatives: 0,
    );
    if (alternatives == 0) return request;
    // Mapbox takes no number, and returns two at most.
    final url = request.url;
    return http.Request(
      request.method,
      url.replace(
        queryParameters: {...url.queryParameters, 'alternatives': 'true'},
      ),
    );
  }
}
