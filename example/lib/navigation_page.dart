import 'dart:async';

import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/drive/drive_view.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/trip_options.dart';
import 'package:navigation_example/voice.dart';

/// Navigates along a route.
class const NavigationPage({
  required final NavigationRoute route,
  required final List<NavigationRoute> alternatives,

  /// The locations of the GPS, or null without it.
  required final Stream<DeviceLocation>? locations,

  /// Whether the user drives a car on the map, instead of a simulation that
  /// follows the route.
  required final bool isDriving,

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
    requestTrafficControls: _requestTrafficControls,
    onSpokenInstruction: (instruction) =>
        unawaited(_voice.speak(instruction.text)),
    onError: (error, _) => _showError(error),
  );

  bool _wasMuted = false;

  /// The drive along [_simulatedRoute], or the one of the user.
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

  Future<List<TrafficControl>> _requestTrafficControls(
    NavigationRoute route,
  ) async {
    // The servers are for light use, and take one request per second.
    if (route.distance > 100000) return const [];
    await Future<void>.delayed(const .new(seconds: 1));
    if (!mounted || route != _controller.route) return const [];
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
        route == _simulatedRoute) {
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
    return Scaffold(
      body: widget.isDriving
          ? DriveView(
              controller: _controller,
              onLocation: _simulatedLocations.add,
              mapStyle: map.style,
              zoom: map.zoom,
              pitch: map.pitch,
              labels: labels,
              style: style,
              hidden: hidden,
              onEnd: end,
            )
          : NavigationView(
              controller: _controller,
              mapStyle: map.style,
              zoom: map.zoom,
              pitch: map.pitch,
              labels: labels,
              style: style,
              hidden: hidden,
              onEnd: end,
            ),
    );
  }
}
