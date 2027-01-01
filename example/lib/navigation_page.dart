import 'dart:async';

import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/trip_options.dart';
import 'package:navigation_example/voice.dart';

/// Navigates along a route.
class const NavigationPage({
  required final NavigationRoute route,
  required final Stream<DeviceLocation> locations,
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
    requestRoute: (from, waypoints) => requestRoute(
      [from.position, for (final waypoint in waypoints) waypoint.position],
      widget.options,
      course: from.course,
    ),
    onSpokenInstruction: (instruction) =>
        unawaited(_voice.speak(instruction.text)),
    onError: (error, _) => _showError(error),
  );

  bool _wasMuted = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTrip);
    _controller.start(
      widget.options.mode.createSession(widget.route),
      widget.locations,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    unawaited(_voice.stop());
    super.dispose();
  }

  void _onTrip() {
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
        style: map.isDark ? NavigationStyle.dark : const NavigationStyle(),
        onEnd: () => Navigator.of(context).pop(),
      ),
    );
  }
}
