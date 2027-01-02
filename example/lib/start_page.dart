import 'dart:async';

import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/app_texts.dart';
import 'package:navigation_example/device_locations.dart';
import 'package:navigation_example/navigation_page.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/start_panel.dart';
import 'package:navigation_example/trip_options.dart';

/// Chooses the route and how to navigate along it.
class const StartPage({
  /// Called when the user chooses a language for the app.
  required final ValueChanged<AppLanguage> onLanguageChanged,
  super.key,
}) extends StatefulWidget {
  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  /// The bay of San Francisco.
  static const _center = GeoPoint(lat: 37.805, lon: -122.434);

  MapController? _map;
  var _settings = const TripSettings();

  NavigationRoute? _route;

  /// The [_route] with the traffic, once it is loaded.
  NavigationRoute? _busyRoute;

  /// The parts of [_busyRoute] with traffic.
  Map<Congestion, List<List<GeoPoint>>> _traffic = const {};
  List<NavigationRoute> _alternatives = const [];
  ElevationProfile? _elevations;
  bool _isLoading = true;

  /// What went wrong, until the user changes something or closes it.
  String? _message;

  /// Ignores a second tap while the GPS starts.
  bool _isStarting = false;

  /// Counts the requests, so that only the latest one shows its route.
  int _requests = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isFirst = _settings.map == null;
    // The dark map in dark mode, until the user chooses another one.
    if (_settings.map == null) {
      _settings = _settings.copyWith(
        map: Theme.of(context).brightness == .dark ? .dark : .colorful,
      );
    }
    final routeKey = _settings.routeKey;
    _settings = _settings.copyWith(
      language: .of(Localizations.localeOf(context)),
    );
    if (isFirst || _settings.routeKey != routeKey) unawaited(_loadRoute());
  }

  AppTexts get _texts => AppTexts.of(context);

  void _change(TripSettings settings) {
    final old = _settings;
    setState(() {
      _settings = settings;
      _message = null;
    });
    if (settings.traffic != old.traffic) unawaited(_loadTraffic());
    if (settings.locationSource == .gps &&
        old.locationSource != .gps &&
        settings.example != null) {
      // A real trip starts where the user is.
      unawaited(_useDeviceLocation(.start));
    }
    if (settings.routeKey != old.routeKey) unawaited(_loadRoute());
  }

  void _clearTraffic() {
    _busyRoute = null;
    _traffic = const {};
  }

  Future<void> _loadTraffic() async {
    setState(_clearTraffic);
    final route = _route;
    final source = _settings.traffic;
    final service = source.service;
    if (route == null || service == null) return;
    try {
      final busy = await service.addTraffic(route);
      if (!mounted || route != _route || source != _settings.traffic) return;
      setState(() {
        _busyRoute = busy;
        _traffic = createTrafficLines(busy);
      });
    } on Object catch (error) {
      if (mounted) _showMessage('$error');
    }
  }

  Future<void> _loadRoute() async {
    final request = ++_requests;
    final settings = _settings;
    final points = settings.points;
    final texts = _texts;
    setState(() {
      _route = null;
      _clearTraffic();
      _elevations = null;
      _isLoading = points != null;
    });
    if (points != null) {
      final routing = createRouting(settings.options);
      // The servers take one request per second.
      if (!settings.isBundled && !routing.isCached(points, alternatives: 2)) {
        await Future<void>.delayed(const .new(seconds: 1));
      }
      if (!mounted || request != _requests) return;
      var routes = const <NavigationRoute>[];
      String? error;
      try {
        routes = settings.isBundled
            ? [await loadExampleRoute()]
            : await routing.requestRoutes(points, alternatives: 2);
      } on RoutingException catch (e) {
        error = e.isNoRoute
            ? texts.noRouteBetween
            : '${texts.serverSays} ${e.message}';
      } on Object catch (e) {
        error = '${texts.routeFailed} $e';
      }
      if (!mounted || request != _requests) return;
      final route = routes.firstOrNull;
      setState(() {
        _isLoading = false;
        _route = route;
        _alternatives = routes.skip(1).toList();
      });
      unawaited(_loadTraffic());
      if (error != null) _showMessage(error);
      if (route != null && !settings.isBundled) {
        unawaited(_loadElevations(route));
      }
    }
    await _showRoute();
  }

  Future<void> _loadElevations(NavigationRoute route) async {
    try {
      // The servers take one request per second.
      await Future<void>.delayed(const .new(seconds: 1));
      if (route != _route) return;
      final elevations = await elevationService.requestProfile(route);
      if (mounted && route == _route) setState(() => _elevations = elevations);
    } on Exception catch (error) {
      // The navigation works without them.
      debugPrint('The elevations could not be loaded: $error');
    }
  }

  Future<void> _showRoute() async {
    final route = _route;
    if (route == null) return;
    await _map?.animateCamera(
      .points([
        for (final point in route.geometry) point.toGeographic(),
      ], margin: const .all(48)),
    );
  }

  Future<void> _useDeviceLocation(TripPoint point) async {
    try {
      final location = await requestDeviceLocation();
      if (!mounted) return;
      if (location == null) return _showMessage(_texts.noPermission);
      _change(_settings.withPoint(point, location));
      if (_settings.points == null) {
        await _map?.animateCamera(
          .position(center: location.toGeographic(), zoom: 14),
        );
      }
    } on Object catch (error) {
      _showUnavailable(error);
    }
  }

  Future<void> _start(NavigationRoute? route) async {
    if (_isStarting) return;
    _isStarting = true;
    try {
      await _navigate(route);
    } finally {
      _isStarting = false;
    }
  }

  /// Navigates along [route], or just follows the user without one.
  Future<void> _navigate(NavigationRoute? route) async {
    final settings = _settings;
    final alternatives = route == null
        ? const <NavigationRoute>[]
        : _alternatives;
    final Stream<DeviceLocation>? locations;
    try {
      locations = settings.locationSource == .gps
          ? await requestDeviceLocations()
          : null;
    } on Object catch (error) {
      return _showUnavailable(error);
    }
    if (!mounted) return;
    if (locations == null && settings.locationSource == .gps) {
      return _showMessage(_texts.noPermission);
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NavigationPage(
          route: route,
          start: route?.geometry.first ?? settings.start ?? _center,
          alternatives: alternatives,
          locations: locations,
          isDriving: settings.locationSource == .drive,
          speedFactor: settings.speed.toDouble(),
          options: settings.options,
          traffic: settings.traffic,
          map: settings.map!,
        ),
      ),
    );
  }

  void _showUnavailable(Object error) {
    if (mounted) _showMessage('${_texts.locationUnavailable} $error');
  }

  void _showMessage(String message) {
    if (mounted) setState(() => _message = message);
  }

  @override
  Widget build(BuildContext context) {
    final map = _buildMap(context);
    final panel = StartPanel(
      settings: _settings,
      onChanged: _change,
      onLanguageChanged: widget.onLanguageChanged,
      onUseDeviceLocation: _useDeviceLocation,
      route: _busyRoute ?? _route,
      elevations: _elevations,
      isLoading: _isLoading,
      message: _message,
      onCloseMessage: () => setState(() => _message = null),
      onStart: () => _start(_route),
      onStartFreeDrive: () => _start(null),
    );
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth >= 800
            ? Row(
                children: [
                  SizedBox(width: 400, child: panel),
                  Expanded(child: map),
                ],
              )
            : Column(
                children: [
                  Expanded(flex: 2, child: map),
                  Expanded(flex: 3, child: panel),
                ],
              ),
      ),
    );
  }

  Widget _buildMap(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = _settings.map!.isDark
        ? NavigationStyle.dark
        : const NavigationStyle();
    return MapLibreMap(
      options: MapOptions(
        style: _settings.map!.style,
        initCamera: .position(
          center: _center.toGeographic(),
          zoom: 11.5,
        ),
      ),
      onMapCreated: (controller) {
        _map = controller;
        unawaited(_showRoute());
      },
      onClick: (event) => _change(
        _settings.withPoint(
          _settings.nextPoint,
          event.point.toGeoPoint(),
        ),
      ),
      layers: [
        PolylineLayer(
          polylines: [
            if (_route case final route?)
              Feature(
                geometry: LineString.from([
                  for (final point in route.geometry) point.toGeographic(),
                ]),
              ),
          ],
          color: const .literal(Color(0xFF2F7DF6)),
          width: const .literal(6),
          anchor: const .belowLabels(),
        ),
        for (final (congestion, color) in [
          (Congestion.moderate, style.moderateTrafficColor),
          (Congestion.heavy, style.heavyTrafficColor),
          (Congestion.severe, style.severeTrafficColor),
        ])
          PolylineLayer(
            polylines: [
              for (final line
                  in _traffic[congestion] ?? const <List<GeoPoint>>[])
                Feature(
                  geometry: LineString.from([
                    for (final point in line) point.toGeographic(),
                  ]),
                ),
            ],
            color: .literal(color),
            width: const .literal(6),
            anchor: const .belowLabels(),
          ),
        for (final (point, color) in [
          (_settings.start, colors.primary),
          (_settings.destination, const Color(0xFFC62828)),
        ])
          CircleLayer(
            points: [
              if (point != null) Feature(geometry: Point(point.toGeographic())),
            ],
            radius: const .literal(8),
            color: .literal(color),
            strokeWidth: const .literal(3),
            strokeColor: const .literal(Color(0xFFFFFFFF)),
          ),
      ],
      children: [
        SourceAttribution(
          backgroundColor: colors.surface,
          iconColor: colors.onSurface,
          textStyle: TextStyle(fontSize: 12, color: colors.onSurface),
        ),
      ],
    );
  }
}
