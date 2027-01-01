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
import 'package:navigation_example/trip_options.dart';

/// A navigation with a car that the user drives, to try what happens away from
/// the route.
///
/// It builds the screen from a [NavigationLayer] and a [NavigationOverlay]
/// instead of a [NavigationView], as the camera follows the car and not the
/// place on the route.
class const DriveView({
  required final NavigationController controller,

  /// Called each second with the place of the car.
  required final ValueChanged<DeviceLocation> onLocation,
  required final MapChoice map,
  required final NavigationLabels labels,
  required final NavigationStyle style,
  required final Set<NavigationPart> hidden,
  required final VoidCallback onEnd,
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
  MapController? _map;

  /// The direction and the zoom of the camera. They follow the car a bit late,
  /// so that its turns are visible.
  late double _bearing;
  double _zoom = 18;

  /// How many levels the user zoomed in.
  double _zoomed = 0;

  @override
  void initState() {
    super.initState();
    final line = widget.controller.route!.geometry;
    _car = Car(position: line.first, heading: line.first.courseTo(line[1]));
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

  void _readControls() {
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
      ..steering += (target - _controls.steering) * 0.2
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
    _readControls();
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
    if (_camera == .following) {
      unawaited(
        _map?.moveCamera(
          .position(
            center: _car.position.toGeographic(),
            bearing: _bearing,
            zoom: _zoom,
            pitch: widget.map.pitch,
            focus: const Alignment(0, 0.3),
          ),
        ),
      );
    }
    _changes.notify();
  }

  double get _maxZoom => switch (widget.map.zoom) {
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
    setState(() => _camera = .free);
    unawaited(
      map.animateCamera(.position(zoom: map.getCamera().zoom + levels)),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final DriveView(:controller, :map, :labels, :style) = widget;
      // The car replaces the arrow.
      final hidden = {...widget.hidden, NavigationPart.user};
      final covered = NavigationOverlay.coveredBy(
        constraints.biggest,
        safeArea: MediaQuery.paddingOf(context),
        hidden: hidden,
      );
      return Stack(
        children: [
          MapLibreMap(
            options: MapOptions(
              style: map.style,
              padding: covered,
              // The keys are for the car.
              gestures: const .new(keyboard: null),
              initCamera: .position(
                center: _car.position.toGeographic(),
                zoom: _zoom,
                bearing: _bearing,
                pitch: map.pitch,
              ),
            ),
            onMapCreated: (map) => _map = map,
            children: [
              NavigationLayer(
                controller: controller,
                // The car moves the camera instead of the place on the route.
                camera: _camera == .overview ? .overview : .free,
                onCameraChanged: (camera) => setState(() => _camera = camera),
                style: style,
                labels: labels,
                hidden: hidden,
              ),
              MapChild(
                onCameraMoveStart: (event) {
                  if (event.reason == .gesture) {
                    setState(() => _camera = .free);
                  }
                },
                child: CarLayer(
                  car: _car,
                  controls: _controls,
                  changes: _changes,
                ),
              ),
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
            right: 16,
            bottom: covered.bottom + 56,
            child: CarControlsView(controls: _touch),
          ),
          Positioned.fill(
            child: NavigationOverlay(
              controller: controller,
              isFollowing: _camera == .following,
              onFollowingChanged: (isFollowing) => setState(
                () => _camera = isFollowing ? .following : .overview,
              ),
              onZoom: _zoomBy,
              onEnd: widget.onEnd,
              style: style,
              labels: labels,
              hidden: hidden,
            ),
          ),
        ],
      );
    },
  );
}

class _Changes extends ChangeNotifier {
  void notify() => notifyListeners();
}
