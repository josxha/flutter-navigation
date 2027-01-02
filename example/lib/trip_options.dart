import 'package:flutter/widgets.dart' show Locale, WidgetsApp;
import 'package:maplibre/maplibre.dart' show MapStyle;
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/simulated_traffic.dart';

/// What to ask a routing server for, besides the points.
typedef RouteOptions = ({
  RoutingServer service,
  TravelMode mode,
  AppLanguage language,
  DistanceUnits units,
});

/// The public routing servers of the app, which need no key.
///
/// NOTICE: Volunteers of FOSSGIS run them for light use: on average 10 requests
/// per minute over all users of an app, and at most one per second. Commercial
/// use is only allowed where routing is not an essential part, so use your own
/// server or a paid service in an app for navigation:
/// https://www.fossgis.de/arbeitsgruppen/osm-server/nutzungsbedingungen/
enum RoutingServer {
  /// https://valhalla.openstreetmap.de
  valhalla('Valhalla', hasVoice: true),

  /// https://routing.openstreetmap.de
  osrm('OSRM', hasVoice: false);

  const new(this.label, {required this.hasVoice});

  final String label;

  /// Whether the service writes instructions to speak, in [AppLanguage]s.
  final bool hasVoice;
}

/// How the user travels.
enum TravelMode {
  car(valhalla: 'auto', osrm: 'car'),
  bicycle(valhalla: 'bicycle', osrm: 'bike'),
  walking(valhalla: 'pedestrian', osrm: 'foot');

  const new({required this.valhalla, required this.osrm});

  /// The names of the routing services.
  final String valhalla;
  final String osrm;

  /// A session with the distances for this speed.
  NavigationSession createSession(NavigationRoute route) => switch (this) {
    .car => NavigationSession(route),
    .bicycle => NavigationSession(
      route,
      offRouteRule: const OffRouteRule(maxDistance: 30),
      arrivalDistance: 20,
    ),
    .walking => NavigationSession(
      route,
      offRouteRule: const OffRouteRule(maxDistance: 25),
      arrivalDistance: 15,
    ),
  };
}

/// The languages of the app and its voice. Valhalla has all of them.
enum AppLanguage {
  english('English', 'en-US'),
  german('Deutsch', 'de-DE'),
  spanish('Español', 'es-ES'),
  french('Français', 'fr-FR'),
  italian('Italiano', 'it-IT'),
  dutch('Nederlands', 'nl-NL'),
  polish('Polski', 'pl-PL'),
  portuguese('Português', 'pt-PT'),
  brazilian('Português (Brasil)', 'pt-BR');

  const new(this.label, this.tag);

  final String label;
  final String tag;

  /// The language of [locale], which is one of the [locales].
  static AppLanguage of(Locale locale) =>
      values.firstWhere((language) => language.locale == locale);

  /// For [WidgetsApp.supportedLocales].
  static List<Locale> get locales => [
    for (final language in values) language.locale,
  ];

  Locale get locale {
    final [language, country] = tag.split('-');
    return Locale(language, country);
  }

  /// The texts of the navigation, with the same units as the voice.
  NavigationLabels labels(DistanceUnits units) =>
      .forLocale(locale, units: units);
}

/// The routes to try without choosing points.
enum ExampleRoute {
  sanFrancisco(
    'San Francisco',
    GeoPoint(lat: 37.79555, lon: -122.3935),
    // Far enough for alternatives.
    GeoPoint(lat: 37.7599, lon: -122.5107),
    units: .imperial,
  ),
  salzburg(
    'Salzburg',
    GeoPoint(lat: 47.812783, lon: 13.047055),
    GeoPoint(lat: 47.794676, lon: 13.049845),
  ),
  berlin(
    'Berlin',
    GeoPoint(lat: 52.5163, lon: 13.3777),
    // Far enough for alternatives.
    GeoPoint(lat: 52.5074, lon: 13.4390),
  ),
  maloja(
    'Maloja',
    GeoPoint(lat: 46.39115, lon: 9.6664),
    GeoPoint(lat: 46.40305, lon: 9.6956),
  ),
  // Through a long tunnel with a toll booth, to another country.
  montBlanc(
    'Mont Blanc',
    GeoPoint(lat: 45.9237, lon: 6.8694),
    GeoPoint(lat: 45.7967, lon: 6.9690),
  );

  const new(
    this.label,
    this.start,
    this.destination, {
    this.units = .metric,
  });

  final String label;
  final GeoPoint start;
  final GeoPoint destination;

  /// The units of the country.
  final DistanceUnits units;
}

/// Where the locations of the trip come from.
enum LocationSource {
  /// Follows the route.
  simulation,

  /// The user drives a car on the map.
  drive,
  gps,
}

/// The maps of the app, which need no key.
enum MapChoice {
  colorful(
    'VersaTiles Colorful',
    MapStyle.url(
      'https://tiles.versatiles.org/assets/styles/colorful/style.json',
    ),
  ),
  dark(
    'VersaTiles Dark',
    MapStyle.url(
      'https://tiles.versatiles.org/assets/styles/eclipse/style.json',
    ),
    isDark: true,
  ),
  liberty(
    'OpenFreeMap Liberty',
    MapStyle.url('https://tiles.openfreemap.org/styles/liberty'),
  ),
  imagery(
    'Mapterhorn',
    MapStyle.json(_imagery),
    // Farther away, as the images are only sharp in and around Switzerland.
    zoom: .dynamic(max: 16),
    pitch: 60,
  );

  const new(
    this.label,
    this.style, {
    this.isDark = false,
    this.zoom = const .dynamic(),
    this.pitch = 50,
  });

  final String label;
  final MapStyle style;

  /// Whether the panels above the map are dark too.
  final bool isDark;

  /// The camera while it follows the user.
  final CameraZoom zoom;
  final double pitch;
}

/// The imagery of Mapterhorn on its terrain.
///
/// The map shows nothing for a tile that is missing. So `detail`, which only
/// exists in and around Switzerland, is above `imagery`, and the terrain stops
/// at the last zoom level that exists everywhere.
const _imagery = '''
{
  "version": 8,
  "sources": {
    "imagery": {
      "type": "raster",
      "tiles": ["https://tiles.mapterhorn.com/imagery/{z}/{x}/{y}.webp"],
      "tileSize": 512,
      "maxzoom": 13,
      "attribution": "<a href='https://mapterhorn.com/attribution'>© Mapterhorn</a>"
    },
    "detail": {
      "type": "raster",
      "tiles": ["https://tiles.mapterhorn.com/imagery/{z}/{x}/{y}.webp"],
      "tileSize": 512,
      "minzoom": 14,
      "maxzoom": 19
    },
    "terrain": {
      "type": "raster-dem",
      "tiles": ["https://tiles.mapterhorn.com/{z}/{x}/{y}.webp"],
      "tileSize": 512,
      "maxzoom": 12,
      "encoding": "terrarium"
    }
  },
  "terrain": {"source": "terrain"},
  "sky": {
    "sky-color": "#6fa8dc",
    "horizon-color": "#e6eef5",
    "fog-color": "#e6eef5",
    "sky-horizon-blend": 0.6,
    "horizon-fog-blend": 0.5,
    "fog-ground-blend": 0.8
  },
  "layers": [
    {"id": "imagery", "type": "raster", "source": "imagery"},
    {"id": "detail", "type": "raster", "source": "detail"}
  ]
}
''';

/// One end of the route.
enum TripPoint { start, destination }

/// Where the traffic on the route comes from.
enum TrafficSource {
  none(null),
  simulation(SimulatedTrafficService.new),
  autobahn(_createAutobahn);

  const TrafficSource(this._create);

  final TrafficService Function()? _create;
  static TrafficService _createAutobahn() =>
      AutobahnTrafficService(requestRoadNumbers: requestRoadNumbers);

  static final _services = <TrafficSource, TrafficService?>{};

  /// The service, always the same one, as it keeps its answers for a while.
  TrafficService? get service =>
      _services.putIfAbsent(this, () => _create?.call());
}

/// Everything that the user chooses before the navigation.
class const TripSettings({
  /// The example to follow, or null for a route between own points.
  final ExampleRoute? example = .sanFrancisco,
  final GeoPoint? _start,
  final GeoPoint? _destination,

  /// Where the route goes on the way, also for an [example].
  final List<GeoPoint> stops = const [],

  /// The units of the last example, as own points are usually close to it.
  final DistanceUnits units = .imperial,

  /// The point that the next tap on the map sets.
  final TripPoint nextPoint = .start,

  /// Whether the next tap on the map adds a stop instead.
  final bool isAddingStop = false,
  final RoutingServer service = .valhalla,
  final TravelMode mode = .car,
  final AppLanguage language = .english,

  final LocationSource locationSource = .simulation,

  /// How much faster than in reality the simulation is.
  final int speed = 3,

  final TrafficSource traffic = .none,

  /// Null until the app knows if it is in dark mode.
  final MapChoice? map,
}) {
  /// The speeds of the simulation.
  static const speeds = [1, 3, 5, 10];

  GeoPoint? get start => example?.start ?? _start;
  GeoPoint? get destination => example?.destination ?? _destination;

  /// The start, the [stops] and the destination, or null until both ends are
  /// chosen.
  List<RoutePoint>? get points => switch ((start, destination)) {
    (final start?, final destination?) => [
      RoutePoint(position: start),
      for (final stop in stops) RoutePoint(position: stop),
      RoutePoint(position: destination),
    ],
    _ => null,
  };

  NavigationLabels get labels => language.labels(units);

  RouteOptions get options =>
      (service: service, mode: mode, language: language, units: units);

  /// What the route depends on.
  Object get routeKey => (
    start,
    // A new list if they change.
    stops,
    destination,
    service,
    mode,
    service.hasVoice ? (language, units) : null,
  );

  /// Whether the app has the response for this route.
  bool get isBundled =>
      example == .sanFrancisco &&
      stops.isEmpty &&
      service == .valhalla &&
      mode == .car &&
      language == .english;

  /// The route after a tap on the map at [coordinate].
  TripSettings withTap(GeoPoint coordinate) => isAddingStop
      ? withStops([...stops, coordinate])
      : withPoint(nextPoint, coordinate);

  /// A route between own points, with [point] at [coordinate].
  TripSettings withPoint(TripPoint point, GeoPoint coordinate) => _copyWith(
    example: null,
    start: point == .start ? coordinate : _start,
    destination: point == .destination ? coordinate : _destination,
    // Those of an example are elsewhere.
    stops: example == null ? stops : const [],
    nextPoint: point == .start ? .destination : .start,
    isAddingStop: false,
  );

  /// The same route with other stops.
  TripSettings withStops(List<GeoPoint> stops) => _copyWith(
    example: example,
    start: _start,
    destination: _destination,
    stops: stops,
    isAddingStop: false,
  );

  /// The route [example], or one between own points if it is null.
  TripSettings withExample(ExampleRoute? example) => _copyWith(
    example: example,
    start: _start,
    destination: _destination,
    stops: const [],
    units: example?.units,
  );

  TripSettings copyWith({
    TripPoint? nextPoint,
    bool? isAddingStop,
    RoutingServer? service,
    TravelMode? mode,
    AppLanguage? language,
    LocationSource? locationSource,
    int? speed,
    TrafficSource? traffic,
    MapChoice? map,
  }) => _copyWith(
    example: example,
    start: _start,
    destination: _destination,
    stops: stops,
    nextPoint: nextPoint,
    isAddingStop: isAddingStop,
    service: service,
    mode: mode,
    language: language,
    locationSource: locationSource,
    speed: speed,
    traffic: traffic,
    map: map,
  );

  TripSettings _copyWith({
    required ExampleRoute? example,
    required GeoPoint? start,
    required GeoPoint? destination,
    required List<GeoPoint> stops,
    DistanceUnits? units,
    TripPoint? nextPoint,
    bool? isAddingStop,
    RoutingServer? service,
    TravelMode? mode,
    AppLanguage? language,
    LocationSource? locationSource,
    int? speed,
    TrafficSource? traffic,
    MapChoice? map,
  }) => TripSettings(
    example: example,
    start: start,
    destination: destination,
    stops: stops,
    units: units ?? this.units,
    nextPoint: nextPoint ?? this.nextPoint,
    isAddingStop: isAddingStop ?? this.isAddingStop,
    service: service ?? this.service,
    mode: mode ?? this.mode,
    language: language ?? this.language,
    locationSource: locationSource ?? this.locationSource,
    speed: speed ?? this.speed,
    traffic: traffic ?? this.traffic,
    map: map ?? this.map,
  );
}
