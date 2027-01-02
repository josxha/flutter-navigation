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
    onError: (error, _) => _setMessage('$error'),
    onEvent: (event) {
      if (event is RouteChanged) _setMessage(null);
    },
  );

  late final _editor = RouteEditor(_controller);
  bool _isEditing = false;

  /// An error that the user has not closed yet.
  String? _message;

  /// Whether the user turned the GPS off to test it.
  bool _isGpsOff = false;

  bool _wasMuted = false;

  /// The drive along [_simulatedRoute], or the one of the user.
  final _simulatedLocations = StreamController<DeviceLocation>();
  StreamSubscription<DeviceLocation>? _simulation;
  NavigationRoute? _simulatedRoute;

  /// Where the simulated driver leaves [_simulatedRoute].
  double? _leavesAt;

  /// How far the simulated driver turns there, in degrees clockwise.
  double _leavingTurn = 0;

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
    } else {
      _controller.startFreeDrive(locations);
    }
  }

  @override
  void dispose() {
    unawaited(_simulation?.cancel());
    _editor.dispose();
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
    if (_simulatedRoute != null && !route.hasLineOf(_simulatedRoute)) {
      _leavesAt = null;
    }
    _simulatedRoute = route;
    unawaited(_simulation?.cancel());
    _simulation = SimulatedDrive(
      route,
      speedFactor: widget.speedFactor,
      startDistance: _controller.state?.distanceOnRoute ?? 0,
      leavesRouteAt: _leavesAt,
      leavingTurn: _leavingTurn,
    ).play().listen(_sendLocation, onDone: _onSimulationEnd);
  }

  /// Goes on along the route if the driver is still on it.
  void _onSimulationEnd() {
    if (_leavesAt == null || _controller.state?.status != .onRoute) return;
    _leavesAt = null;
    _simulatedRoute = null;
    _simulate();
  }

  /// Where the simulated driver can leave the route, or null if that is not
  /// possible.
  double? get _leavingPlace {
    final state = _controller.state;
    if (_leavesAt != null || state == null || state.status != .onRoute) {
      return null;
    }
    return max(state.distanceOnRoute, 1);
  }

  /// Where the next turn is, or null if there is none to miss.
  double? get _nextTurn {
    final state = _controller.state;
    // The last one is the destination.
    if (_leavingPlace == null ||
        state!.route.steps.length <= state.stepIndex + 2) {
      return null;
    }
    return state.distanceOnRoute + state.distanceToManeuver;
  }

  void _leaveRouteAt(double? distance, {double turn = 0}) {
    if (distance == null) return;
    setState(() {
      _leavesAt = distance;
      _leavingTurn = turn;
    });
    _simulatedRoute = null;
    _simulate();
  }

  void _onTrip() {
    _simulate();
    if (_isEditing && _controller.state?.status == .arrived) {
      setState(() => _isEditing = false);
    }
    final isMuted = _controller.isMuted;
    if (isMuted && !_wasMuted) unawaited(_voice.stop());
    _wasMuted = isMuted;
  }

  void _setMessage(String? message) {
    if (mounted && message != _message) setState(() => _message = message);
  }

  /// Sends a location that doesn't come from the GPS.
  void _sendLocation(DeviceLocation location) {
    if (!_isGpsOff) _simulatedLocations.add(location);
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
            : (event) => unawaited(_editor.add(event.point.toGeoPoint())),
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
              onLocation: _sendLocation,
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
                  onClose: () => setState(() => _isEditing = false),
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
      listenable: _controller,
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
              onMissTurn: _nextTurn == null
                  ? null
                  : () => _leaveRouteAt(_nextTurn),
              onLeaveRoute: _leavingPlace == null
                  ? null
                  : () => _leaveRouteAt(_leavingPlace, turn: 90),
              isGpsOff: _isGpsOff,
              onGpsOffChanged: (isOff) => setState(() => _isGpsOff = isOff),
            ),
        ],
      ),
    ),
  );
}
