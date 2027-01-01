import 'dart:async';

import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/trip_options.dart';
import 'package:navigation_example/voice.dart';

/// Navigates along a route.
class const NavigationPage({
  required final NavigationRoute route,
  required final List<NavigationRoute> alternatives,

  /// The locations of the GPS, or null to simulate the drive.
  required final Stream<DeviceLocation>? locations,

  /// How much faster than in reality the simulation is.
  required final double speedFactor,
  required final RouteOptions options,
  required final MapChoice map,
  super.key,
}) extends StatefulWidget {
  @override
  State<NavigationPage> createState() => _NavigationPageState();
}

class _NavigationPageState extends State<NavigationPage> {
  late final _voice = Voice(widget.options.language.tag);
  late final NavigationController _controller = NavigationController(
    requestRoute: (from, waypoints) => createRouting(
      widget.options,
    ).reroute(from, waypoints, alternatives: 2),
    onSpokenInstruction: (instruction) =>
        unawaited(_voice.speak(instruction.text)),
    onError: (error, _) => _showError(error),
  );

  bool _wasMuted = false;

  /// The drive along [_simulatedRoute].
  final _simulatedLocations = StreamController<DeviceLocation>();
  StreamSubscription<DeviceLocation>? _simulation;
  NavigationRoute? _simulatedRoute;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTrip);
    _controller.start(
      widget.options.mode.createSession(widget.route),
      widget.locations ?? _simulatedLocations.stream,
      alternatives: widget.alternatives,
    );
  }

  @override
  void dispose() {
    unawaited(_simulation?.cancel());
    _controller.dispose();
    unawaited(_simulatedLocations.close());
    unawaited(_voice.stop());
    super.dispose();
  }

  /// Drives along the route of the trip, also after the user chose another one.
  void _simulate() {
    final route = _controller.route;
    if (widget.locations != null || route == null || route == _simulatedRoute) {
      return;
    }
    _simulatedRoute = route;
    unawaited(_simulation?.cancel());
    _simulation = SimulatedDrive(
      route,
      speedFactor: widget.speedFactor,
      startDistance: _controller.state?.distanceOnRoute ?? 0,
    ).play().listen(_simulatedLocations.add);
  }

  void _onTrip() {
    _simulate();
    final isMuted = _controller.isMuted;
    if (isMuted && !_wasMuted) unawaited(_voice.stop());
    _wasMuted = isMuted;
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$error')));
  }

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    return Scaffold(
      body: NavigationView(
        controller: _controller,
        mapStyle: map.style,
        zoom: map.zoom,
        pitch: map.pitch,
        labels: widget.options.language.labels,
        style: map.isDark ? NavigationStyle.dark : const NavigationStyle(),
        // The limits are for cars.
        hidden: widget.options.mode == .car ? const {} : const {.speedLimit},
        onEnd: () => Navigator.of(context).pop(),
      ),
    );
  }
}
