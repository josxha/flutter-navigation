import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/drive/car.dart';
import 'package:navigation_example/drive/car_controls_view.dart';
import 'package:navigation_example/drive/car_layer.dart';

/// A navigation with a car that the user drives, to try what happens away from
/// the route.
///
/// It builds the screen from a [NavigationLayer] and a [NavigationOverlay]
/// instead of a [NavigationView], as the camera follows the car and not the
/// place on the route.
class const DriveView({
  required final NavigationController controller,

  /// Where the car starts.
  required final GeoPoint start,

  /// Called each second with the place of the car.
  required final ValueChanged<DeviceLocation> onLocation,
  required final MapStyle mapStyle,

  /// The camera comes as close as this, or a bit closer.
  required final CameraZoom zoom,
  required final double pitch,
  required final NavigationLabels labels,
  required final NavigationStyle style,
  required final Set<NavigationPart> hidden,
  required final VoidCallback onEnd,

  /// Further widgets and layers of the map.
  final List<Widget> mapChildren = const [],
  super.key,
}) extends StatefulWidget {
  @override
  State<DriveView> createState() => _DriveViewState();
}

class _DriveViewState extends State<DriveView>
    with SingleTickerProviderStateMixin {
  /// The keys for the car. They are the same as on a real keyboard with
  /// another layout.
  static const List<PhysicalKeyboardKey> _left = [
    PhysicalKeyboardKey.arrowLeft,
    PhysicalKeyboardKey.keyA,
  ];
  static const List<PhysicalKeyboardKey> _right = [
    PhysicalKeyboardKey.arrowRight,
    PhysicalKeyboardKey.keyD,
  ];
  static const List<PhysicalKeyboardKey> _gas = [
    PhysicalKeyboardKey.arrowUp,
    PhysicalKeyboardKey.keyW,
  ];
  static const List<PhysicalKeyboardKey> _brake = [
    PhysicalKeyboardKey.arrowDown,
    PhysicalKeyboardKey.keyS,
    PhysicalKeyboardKey.space,
  ];

  late final Car _car;

  /// What the buttons on the screen do, and that together with the keyboard.
  final _touch = CarControls();
  final _controls = CarControls();
  final _changes = _Changes();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastTick = .zero;
  double _sinceLocation = 0;

  NavigationCamera _camera = .following;

  /// Whether the camera arrived at the car and moves along.
  bool _isTracking = true;
  MapController? _map;

  /// The direction and the zoom of the camera. They follow the car a bit late,
  /// so that its turns are visible.
  late double _bearing;
  double _zoom = 18;

  /// How much the camera is still away from the car.
  double _offsetLat = 0;
  double _offsetLon = 0;
  double _offsetPitch = 0;

  /// How many levels the user zoomed in.
  double _zoomed = 0;

  @override
  void initState() {
    super.initState();
    final route = widget.controller.route;
    _car = Car(
      position: widget.start,
      heading: route?.courseAt(0) ?? 0,
    );
    _bearing = _car.heading;
    widget.onLocation(_car.locate(DateTime.now()));
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _changes.dispose();
    super.dispose();
  }

  /// Keeps the keys of the car from moving the focus and pressing buttons.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) =>
      const [
        _left,
        _right,
        _gas,
        _brake,
      ].any((keys) => keys.contains(event.physicalKey))
      ? .handled
      : .ignored;

  void _readControls(double seconds) {
    final keys = HardwareKeyboard.instance.physicalKeysPressed;
    final target = switch ((
      _left.any(keys.contains),
      _right.any(keys.contains),
    )) {
      (true, false) => -1.0,
      (false, true) => 1.0,
      _ => _touch.steering,
    };
    _controls
      // A key is either pressed or not, so the wheel needs some time.
      ..steering =
          target + (_controls.steering - target) * exp(-seconds / 0.075)
      ..isGasPressed = _touch.isGasPressed || _gas.any(keys.contains)
      ..isBrakePressed = _touch.isBrakePressed || _brake.any(keys.contains);
  }

  void _onTick(Duration elapsed) {
    // After a pause, the car goes on where it was.
    final seconds = min(
      0.1,
      (elapsed - _lastTick).inMicroseconds / Duration.microsecondsPerSecond,
    );
    _lastTick = elapsed;
    _readControls(seconds);
    _car.drive(_controls, seconds);
    _sinceLocation += seconds;
    if (_sinceLocation >= 1) {
      _sinceLocation = 0;
      widget.onLocation(_car.locate(DateTime.now()));
    }
    final left = exp(-seconds / 0.3);
    _bearing = _car.heading - _turnTo(_bearing, _car.heading) * left;
    final zoom = min(18, _maxZoom) - _car.speed.abs() / 25 + _zoomed;
    _zoom = zoom + (_zoom - zoom) * left;
    _offsetLat *= left;
    _offsetLon *= left;
    _offsetPitch *= left;
    if (_isTracking) unawaited(_map?.moveCamera(_cameraPosition));
    _changes.notify();
  }

  CameraUpdate get _cameraPosition => .position(
    center: Geographic(
      lon: _car.position.lon + _offsetLon,
      lat: _car.position.lat + _offsetLat,
    ),
    bearing: _bearing,
    zoom: _zoom,
    pitch: widget.pitch + _offsetPitch,
    focus: const Alignment(0, 0.3),
  );

  void _setCamera(NavigationCamera camera) {
    setState(() => _camera = camera);
    _isTracking = false;
    final map = _map;
    if (camera != .following || map == null) return;
    unawaited(
      map.animateCamera(_cameraPosition).then((_) {
        if (!mounted || _camera != .following) return;
        // The car moved on while the camera came.
        final CameraPosition(:center, :bearing, :zoom, :pitch) = map
            .getCamera();
        _offsetLat = center.lat - _car.position.lat;
        _offsetLon = _turnTo(_car.position.lon, center.lon);
        _offsetPitch = pitch - widget.pitch;
        _bearing = bearing;
        _zoom = zoom;
        _isTracking = true;
      }),
    );
  }

  double get _maxZoom => switch (widget.zoom) {
    DynamicZoom(:final max) => max + 1,
    FixedZoom(:final zoom) => zoom,
    _ => 18,
  };

  /// The turn between two directions, from -180 to 180.
  static double _turnTo(double from, double to) =>
      (to - from + 540) % 360 - 180;

  void _zoomBy(double levels) {
    if (_camera == .following) {
      _zoomed = (_zoomed + levels).clamp(-6, 2);
      return;
    }
    final map = _map;
    if (map == null) return;
    _setCamera(.free);
    unawaited(
      map.animateCamera(.position(zoom: map.getCamera().zoom + levels)),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final DriveView(:controller, :labels, :style) = widget;
      // The car replaces the arrow.
      final hidden = {
        ...widget.hidden,
        NavigationPart.user,
        // The gas needs their place on a small phone or in landscape.
        if (constraints.maxHeight < 600) NavigationPart.zoomButtons,
      };
      final hiddenOnScreen = {
        ...hidden,
        if (controller.isFreeDrive) ...NavigationOverlay.hiddenWithoutRoute,
      };
      final covered = NavigationOverlay.coveredBy(
        constraints.biggest,
        safeArea: MediaQuery.paddingOf(context),
        hidden: hiddenOnScreen,
      );
      return Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: Stack(
          children: [
            MapLibreMap(
              options: MapOptions(
                style: widget.mapStyle,
                padding: covered,
                // The keys are for the car.
                gestures: const .new(keyboard: null),
                initCamera: .position(
                  center: _car.position.toGeographic(),
                  zoom: _zoom,
                  bearing: _bearing,
                  pitch: widget.pitch,
                ),
              ),
              onMapCreated: (map) => _map = map,
              children: [
                NavigationLayer(
                  controller: controller,
                  // The car moves the camera instead of the place on the route.
                  camera: _camera == .overview ? .overview : .free,
                  onCameraChanged: _setCamera,
                  style: style,
                  labels: labels,
                  hidden: hidden,
                ),
                MapChild(
                  onCameraMoveStart: (event) {
                    if (event.reason == .gesture) _setCamera(.free);
                  },
                  child: CarLayer(
                    car: _car,
                    controls: _controls,
                    changes: _changes,
                  ),
                ),
                ...widget.mapChildren,
                SourceAttribution(
                  backgroundColor: style.surfaceColor,
                  iconColor: style.onSurfaceColor,
                  textStyle: style.text(style.onSurfaceColor, size: 12),
                  padding: .only(
                    right: 10,
                    bottom:
                        covered.bottom -
                        MediaQuery.paddingOf(context).bottom +
                        10,
                  ),
                ),
              ],
            ),
            Positioned(
              left: covered.left + 16,
              right: covered.right + 16,
              bottom: covered.bottom + 56,
              child: CarControlsView(controls: _touch),
            ),
            Positioned.fill(
              child: NavigationOverlay(
                controller: controller,
                isFollowing: _camera == .following,
                onFollowingChanged: (isFollowing) =>
                    _setCamera(isFollowing ? .following : .overview),
                onZoom: _zoomBy,
                onEnd: widget.onEnd,
                style: style,
                labels: labels,
                hidden: hidden,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Changes extends ChangeNotifier {
  void notify() => notifyListeners();
}
