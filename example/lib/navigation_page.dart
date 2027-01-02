import 'dart:async';

import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/app_texts.dart';
import 'package:navigation_example/drive/drive_view.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/trip_options.dart';
import 'package:navigation_example/voice.dart';

/// Navigates along a route, or follows the user without one.
class const NavigationPage({
  /// Null to drive without a route.
  required final NavigationRoute? route,

  /// Where the car starts.
  required final GeoPoint start,
  required final List<NavigationRoute> alternatives,

  /// The locations of the GPS, or null without it.
  required final Stream<DeviceLocation>? locations,

  /// Whether the user drives a car on the map, instead of a simulation that
  /// follows the route.
  required final bool isDriving,

  /// How much faster than in reality the simulation is.
  required final double speedFactor,
  required final RouteOptions options,
  required final TrafficSource traffic,
  required final MapChoice map,
  super.key,
}) extends StatefulWidget {
  @override
  State<NavigationPage> createState() => _NavigationPageState();
}

class _NavigationPageState extends State<NavigationPage> {
  /// Remembers which server failed.
  late final RoutingService _routing = createRouting(widget.options);

  late final _voice = Voice(widget.options.language.tag);
  late final NavigationController _controller = NavigationController(
    requestRoute: _requestRoute,
    requestTraffic: widget.traffic.service?.addTraffic,
    requestTrafficControls: _requestTrafficControls,
    onSpokenInstruction: (instruction) =>
        unawaited(_voice.speak(instruction.text)),
    onError: (error, _) => _showMessage('$error'),
  );

  /// Whether the user saw the hint about stops, which covers a part of the
  /// screen.
  static bool _hasShownHint = false;

  bool _wasMuted = false;

  /// The drive along [_simulatedRoute], or the one of the user.
  final _simulatedLocations = StreamController<DeviceLocation>();
  StreamSubscription<DeviceLocation>? _simulation;
  NavigationRoute? _simulatedRoute;

  /// Where the simulated driver misses a turn of [_simulatedRoute].
  double? _missedTurn;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTrip);
    final locations = widget.locations ?? _simulatedLocations.stream;
    if (widget.route case final route?) {
      _controller.start(
        widget.options.mode.createSession(route),
        locations,
        alternatives: widget.alternatives,
      );
      if (!_hasShownHint) {
        _hasShownHint = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showMessage(AppTexts.of(context).addStopHint);
        });
      }
    } else {
      _controller.startFreeDrive(locations);
    }
  }

  @override
  void dispose() {
    unawaited(_simulation?.cancel());
    _controller.dispose();
    unawaited(_simulatedLocations.close());
    unawaited(_voice.stop());
    super.dispose();
  }

  Future<List<NavigationRoute>> _requestRoute(
    DeviceLocation from,
    List<RoutePoint> waypoints,
  ) => _routing.reroute(from, waypoints, alternatives: 2);

  Future<List<TrafficControl>> _requestTrafficControls(
    NavigationRoute route,
  ) async {
    // The servers are for light use, and take one request per second.
    if (route.distance > 100000) return const [];
    await Future<void>.delayed(const .new(seconds: 1));
    if (!mounted || !route.hasLineOf(_controller.route)) return const [];
    try {
      return await createTrafficControlService(
        widget.options.mode,
      ).requestTrafficControls(route);
    } on Exception catch (error) {
      // The navigation works without them.
      debugPrint('The traffic lights could not be loaded: $error');
      return const [];
    }
  }

  /// Drives along the route of the trip, also after the user chose another one.
  void _simulate() {
    final route = _controller.route;
    if (widget.locations != null ||
        widget.isDriving ||
        route == null ||
        // New traffic changes the speed.
        (route.hasLineOf(_simulatedRoute) &&
            route.duration == _simulatedRoute?.duration)) {
      return;
    }
    if (!route.hasLineOf(_simulatedRoute)) _missedTurn = null;
    _simulatedRoute = route;
    unawaited(_simulation?.cancel());
    _simulation = SimulatedDrive(
      route,
      speedFactor: widget.speedFactor,
      startDistance: _controller.state?.distanceOnRoute ?? 0,
      leavesRouteAt: _missedTurn,
    ).play().listen(_simulatedLocations.add, onDone: _onSimulationEnd);
  }

  /// Goes on along the route if that is straight on at the missed turn.
  void _onSimulationEnd() {
    if (_missedTurn == null || _controller.state?.status != .onRoute) return;
    _missedTurn = null;
    _simulatedRoute = null;
    _simulate();
  }

  /// Where the next turn is, or null if the simulation can't miss it.
  double? get _nextTurn {
    final state = _controller.state;
    if (widget.locations != null ||
        widget.isDriving ||
        _missedTurn != null ||
        state == null ||
        state.status != .onRoute ||
        // The last one is the destination.
        state.route.steps.length <= state.stepIndex + 2) {
      return null;
    }
    return state.distanceOnRoute + state.distanceToManeuver;
  }

  void _missTurn() {
    final turn = _nextTurn;
    if (turn == null) return;
    setState(() => _missedTurn = turn);
    _simulatedRoute = null;
    _simulate();
  }

  void _onTrip() {
    _simulate();
    final isMuted = _controller.isMuted;
    if (isMuted && !_wasMuted) unawaited(_voice.stop());
    _wasMuted = isMuted;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Drives over [position] next, before the other stops.
  Future<void> _addStop(GeoPoint position) async {
    final state = _controller.state;
    if (state == null || state.status == .arrived) return;
    final texts = AppTexts.of(context);
    _showMessage(texts.loadingRoute);
    if (_controller.isChangingWaypoints) return;
    try {
      final change = await _controller.changeWaypoints([
        RoutePoint(position: position),
        ...state.remainingWaypoints,
      ]);
      if (!mounted) return;
      switch (change) {
        case .noRoute:
          _showMessage(texts.noRouteBetween);
        case .changed || .canceled:
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
      }
    } on Exception catch (error) {
      _showMessage('$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final NavigationPage(:map, :options) = widget;
    final units = options.units;
    final labels = options.language.labels(units);
    final style = (map.isDark ? NavigationStyle.dark : const NavigationStyle())
        .copyWith(
          speedLimitDesign: units == .imperial ? .unitedStates : null,
        );
    // The limits are for cars.
    final hidden = options.mode == .car
        ? const <NavigationPart>{}
        : const {NavigationPart.speedLimit};
    void end() => Navigator.of(context).pop();
    final mapChildren = [
      MapChild(
        onLongClick: (event) => _addStop(event.point.toGeoPoint()),
        child: const SizedBox.shrink(),
      ),
    ];
    return Scaffold(
      body: widget.isDriving
          ? DriveView(
              controller: _controller,
              start: widget.start,
              onLocation: _simulatedLocations.add,
              mapStyle: map.style,
              zoom: map.zoom,
              pitch: map.pitch,
              labels: labels,
              style: style,
              hidden: hidden,
              onEnd: end,
              mapChildren: mapChildren,
            )
          : Stack(
              children: [
                NavigationView(
                  controller: _controller,
                  mapStyle: map.style,
                  zoom: map.zoom,
                  pitch: map.pitch,
                  labels: labels,
                  style: style,
                  hidden: hidden,
                  onEnd: end,
                  mapChildren: mapChildren,
                ),
                _buildMissButton(style, hidden),
              ],
            ),
    );
  }

  /// Lets the simulated driver miss the next turn, to see a new route.
  Widget _buildMissButton(NavigationStyle style, Set<NavigationPart> hidden) =>
      LayoutBuilder(
        builder: (context, constraints) => Padding(
          padding:
              NavigationOverlay.coveredBy(
                constraints.biggest,
                safeArea: MediaQuery.paddingOf(context),
                hidden: hidden,
              ) +
              // Above the name of the road.
              const .only(left: 12, bottom: 56),
          child: Align(
            alignment: .bottomLeft,
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => _nextTurn == null
                  ? const SizedBox.shrink()
                  : FloatingActionButton.small(
                      tooltip: AppTexts.of(context).missTurn,
                      backgroundColor: style.surfaceColor,
                      foregroundColor: style.onSurfaceColor,
                      onPressed: _missTurn,
                      child: const Icon(Icons.wrong_location_outlined),
                    ),
            ),
          ),
        ),
      );
}
