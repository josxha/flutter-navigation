import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/routing/osrm_service.dart';

/// Requests routes from the
/// [Directions API](https://docs.mapbox.com/api/navigation/directions/) of
/// Mapbox.
///
/// It has no cache, as the
/// [terms of Mapbox](https://www.mapbox.com/legal/product-terms) don't allow to
/// store the routes. As we read them, they also want mobile apps to use the
/// SDKs of Mapbox, and apps for vehicles to have another license. Ask Mapbox
/// before you use it in an app.
///
/// {@category Routing services}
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
  }) : _hasAlternatives = profile != 'walking',
       super(
         url: Uri.https('api.mapbox.com', '/directions/v5/mapbox/$profile', {
           'access_token': accessToken,
         }),
         parameters: {
           // Mapbox sends the annotations only with the whole line.
           'overview': 'full',
           'annotations': [
             'duration',
             if (profile.startsWith('driving')) 'maxspeed',
             if (profile == 'driving-traffic') 'congestion',
           ].join(','),
           'language': language,
           'banner_instructions': 'true',
           'voice_instructions': 'true',
           'voice_units': switch (units) {
             .imperial => 'imperial',
             .imperialYards => 'british_imperial',
             .metric || .nautical => 'metric',
           },
           ...parameters,
         },
       );

  final bool _hasAlternatives;

  // Mapbox takes no number, and returns two at most.
  @override
  String? alternativesParameter(int alternatives) =>
      alternatives > 0 && _hasAlternatives ? 'true' : null;
}
