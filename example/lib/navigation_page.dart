import 'dart:async';
import 'dart:math';

import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/app_texts.dart';
import 'package:navigation_example/debug_menu.dart';
import 'package:navigation_example/drive/drive_view.dart';
import 'package:navigation_example/message_card.dart';
import 'package:navigation_example/route_editor.dart';
import 'package:navigation_example/route_editor_card.dart';
import 'package:navigation_example/routing.dart';
import 'package:navigation_example/trip_options.dart';
import 'package:navigation_example/trip_simulation.dart';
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
  late final RoutingService _routing = routingFor(widget.options);

  late final _voice = Voice(widget.options.language.tag);
  late final NavigationController _controller = NavigationController(
    requestRoute: _requestRoute,
    requestTraffic: widget.traffic.service?.addTraffic,
    requestTrafficControls: _requestTrafficControls,
    onSpokenInstruction: (instruction) =>
        unawaited(_voice.speak(instruction.text)),
    onError: (error, _) => _setMessage('$error'),
    onEvent: (event) {
      if (event is RouteChanged) _setMessage(null);
    },
  );

  late final _editor = RouteEditor(_controller);
  bool _isEditing = false;

  /// An error that the user has not closed yet.
  String? _message;

  bool _wasMuted = false;

  late final _simulation = TripSimulation(
    _controller,
    followsRoute: widget.locations == null && !widget.isDriving,
    speedFactor: widget.speedFactor,
  );

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTrip);
    _editor.addListener(_onEdit);
    final locations = widget.locations ?? _simulation.locations;
    if (widget.route case final route?) {
      _controller.start(
        widget.options.mode.createSession(route),
        locations,
        alternatives: widget.alternatives,
      );
    } else {
      _controller.startFreeDrive(locations);
    }
  }

  @override
  void dispose() {
    _editor.dispose();
    _simulation.dispose();
    _controller.dispose();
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

  void _onTrip() {
    if (_isEditing && _controller.state?.status == .arrived) {
      setState(() => _isEditing = false);
    }
    final isMuted = _controller.isMuted;
    if (isMuted && !_wasMuted) unawaited(_voice.stop());
    _wasMuted = isMuted;
  }

  /// Shows an error that comes after the user closed the editor.
  void _onEdit() {
    final error = _editor.error;
    if (_isEditing || error == null) return;
    _setMessage(error.describe(AppTexts.of(context)));
    _editor.discardFailed();
  }

  void _setMessage(String? message) {
    if (mounted && message != _message) setState(() => _message = message);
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
        onClick: !_isEditing
            ? null
            : (event) => _editor.add(event.point.toGeoPoint()),
        child: const SizedBox.shrink(),
      ),
    ];
    return Scaffold(
      body: Stack(
        children: [
          if (widget.isDriving)
            DriveView(
              controller: _controller,
              start: widget.start,
              onLocation: _simulation.send,
              mapStyle: map.style,
              zoom: map.zoom,
              pitch: map.pitch,
              labels: labels,
              style: style,
              hidden: hidden,
              onEnd: end,
              mapChildren: mapChildren,
            )
          else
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
          Positioned.fill(child: _buildTools(hidden)),
        ],
      ),
    );
  }

  /// The buttons and cards of the app above the navigation.
  Widget _buildTools(Set<NavigationPart> hidden) => LayoutBuilder(
    builder: (context, constraints) {
      const margin = 12.0;
      final covered = NavigationOverlay.coveredBy(
        constraints.biggest,
        safeArea: MediaQuery.paddingOf(context),
        hidden: hidden,
        isFreeDrive: widget.route == null,
      );
      final safeArea = MediaQuery.paddingOf(context);
      return Stack(
        children: [
          if (_isEditing)
            Positioned(
              left: safeArea.left + margin,
              bottom: safeArea.bottom + margin,
              width: min(380, constraints.maxWidth - 2 * margin),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * 0.5,
                ),
                child: RouteEditorCard(
                  editor: _editor,
                  controller: _controller,
                  onClose: () {
                    _editor.discardFailed();
                    setState(() => _isEditing = false);
                  },
                ),
              ),
            )
          else
            Positioned(
              left: covered.left + margin,
              // Above the name of the road, or the joystick.
              bottom: covered.bottom + (widget.isDriving ? 192 : 56),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: min(
                    380,
                    constraints.maxWidth - covered.left - 2 * margin,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: margin,
                  children: [
                    if (_message case final message?)
                      MessageCard(
                        message: message,
                        onClose: () => _setMessage(null),
                      ),
                    _buildButtons(),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _buildButtons() => ExcludeFocus(
    // The keys are for the car.
    excluding: widget.isDriving,
    child: ListenableBuilder(
      listenable: Listenable.merge([_controller, _simulation]),
      builder: (context, _) => Row(
        mainAxisSize: .min,
        spacing: 4,
        children: [
          if (_controller.state case final state? when state.status != .arrived)
            FloatingActionButton.small(
              heroTag: null,
              tooltip: AppTexts.of(context).editRoute,
              onPressed: () => setState(() => _isEditing = true),
              child: const Icon(Icons.edit_road),
            ),
          if (widget.locations == null)
            DebugMenu(
              isSimulation: !widget.isDriving,
              onMissTurn: _simulation.canMissTurn ? _simulation.missTurn : null,
              onLeaveRoute: _simulation.canLeaveRoute
                  ? _simulation.leaveRoute
                  : null,
              isGpsOff: _simulation.isGpsOff,
              onGpsOffChanged: (isOff) => _simulation.isGpsOff = isOff,
            ),
        ],
      ),
    ),
  );
}
