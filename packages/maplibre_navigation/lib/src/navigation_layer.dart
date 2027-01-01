import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/conversions.dart';
import 'package:maplibre_navigation/src/user_arrow.dart';
import 'package:maplibre_navigation/src/user_motion.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// What the camera of a [NavigationLayer] shows.
enum NavigationCamera {
  /// The user, with the direction of travel on top.
  following,

  /// The whole route.
  overview,

  /// What the user moved the map to.
  free,
}

/// Shows the route and the user of [controller] on a [MapLibreMap], and moves
/// its camera. Use it in [MapLibreMap.children].
class const NavigationLayer({
  /// The trip to show.
  required final NavigationController controller,

  super.key,

  /// What the camera shows.
  final NavigationCamera camera = .following,

  /// Called with [NavigationCamera.free] when the user moves the map. Without
  /// it, the camera doesn't follow again after that.
  final ValueChanged<NavigationCamera>? onCameraChanged,

  /// The colors of the route and the user.
  final NavigationStyle style = const NavigationStyle(),

  /// The zoom while following.
  final double zoom = 17,

  /// The pitch in degrees while following.
  final double pitch = 50,

  /// Where the user is in the visible area of the map while following.
  final Alignment alignment = const Alignment(0, 0.6),
}) extends StatefulWidget {
  @override
  State<NavigationLayer> createState() => _NavigationLayerState();
}

class _NavigationLayerState extends State<NavigationLayer>
    with SingleTickerProviderStateMixin {
  /// The usual time between two locations, for a steady movement.
  static const _glideSeconds = 1.0;

  /// How fast the camera catches up with the user when it starts to track.
  static const _catchUpSeconds = 0.25;

  /// The route that [_line] shows.
  NavigationRoute? _route;
  List<Feature<LineString>> _line = const [];
  List<Feature<Point>> _destination = const [];
  List<Feature<LineString>> _traveled = const [];

  TripState? _current;

  /// Whether the camera arrived at the user and moves along.
  bool _isTracking = false;

  /// Counts the camera moves, so that only the latest one starts to track.
  int _moves = 0;
  Uint8List? _arrow;
  Color? _arrowColor;

  final _motion = UserMotion();

  /// The user as the map shows it.
  final _shown = ValueNotifier<UserPose?>(null);

  /// How far [_shown] is on the way to [_current], from 0 to 1.
  double _progress = 1;

  /// Runs until the user and the camera arrived.
  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastTick = .zero;

  /// How many degrees the tracking camera is still away from the user.
  double _offsetLat = 0;
  double _offsetLng = 0;
  double _offsetBearing = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTrip);
    _readTrip();
    unawaited(_loadArrow());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_moves == 0) _moveCamera();
  }

  @override
  void didUpdateWidget(NavigationLayer old) {
    super.didUpdateWidget(old);
    if (widget.controller != old.controller) {
      old.controller.removeListener(_onTrip);
      widget.controller.addListener(_onTrip);
      _readTrip();
    }
    if (widget.style.routeColor != old.style.routeColor) {
      unawaited(_loadArrow());
    }
    if (widget.controller != old.controller ||
        widget.camera != old.camera ||
        widget.zoom != old.zoom ||
        widget.alignment != old.alignment ||
        widget.pitch != old.pitch) {
      _moveCamera();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTrip);
    _ticker.dispose();
    _shown.dispose();
    super.dispose();
  }

  void _onTrip() {
    final hadLocation = _current != null;
    final route = _route;
    setState(_readTrip);
    final isNewRoute = route != _route;
    if ((!hadLocation && _current != null) ||
        (isNewRoute && widget.camera == .overview)) {
      _moveCamera();
    }
  }

  void _readTrip() {
    final controller = widget.controller;
    final route = controller.route;
    if (route != _route) {
      _route = route;
      _current = null;
      _traveled = const [];
      _line = route == null ? const [] : [_feature(route.geometry)];
      _destination = [
        if (route?.geometry.last case final end?)
          Feature(geometry: Point(end.toGeographic())),
      ];
    }
    final state = controller.state;
    if (state == _current) return;
    final previous = _current;
    _current = state;
    // The user is still gliding from the previous place to the current one.
    if (previous != null && previous.status != .offRoute) {
      _traveled = [_feature(_traveledLine(previous))];
    }
    if (state != null) _moveUser(state);
  }

  void _moveUser(TripState state) {
    _motion.moveTo(state, shown: _shown.value, progress: _progress);
    if (_shown.value == null) {
      _progress = 1;
      _shown.value = _motion.at(1);
    } else {
      _progress = 0;
      _startTicker();
    }
  }

  void _startTicker() {
    if (_ticker.isActive) return;
    _lastTick = .zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final seconds =
        (elapsed - _lastTick).inMicroseconds / Duration.microsecondsPerSecond;
    _lastTick = elapsed;
    _progress = MediaQuery.maybeDisableAnimationsOf(context) ?? false
        ? 1
        : min(1, _progress + seconds / _glideSeconds);
    _shown.value = _motion.at(_progress);
    final hasArrived = !_isTracking || _trackUser(seconds);
    if (_progress == 1 && hasArrived) _ticker.stop();
  }

  /// Moves the camera with the user. Returns whether it has arrived.
  bool _trackUser(double seconds) {
    final user = _shown.value;
    final map = MapController.maybeOf(context);
    if (user == null || map == null) return true;
    final left = exp(-seconds / _catchUpSeconds);
    _offsetLat *= left;
    _offsetLng *= left;
    _offsetBearing *= left;
    final course = user.course;
    unawaited(
      map.moveCamera(
        .position(
          center: Geographic(
            lon: user.position.lon + _offsetLng,
            lat: user.position.lat + _offsetLat,
          ),
          bearing: course == null ? null : course + _offsetBearing,
          focus: widget.alignment,
        ),
      ),
    );
    return max(_offsetLat.abs(), _offsetLng.abs()) < 1e-7 &&
        _offsetBearing.abs() < 0.1;
  }

  void _startTracking(MapController map) {
    final user = _shown.value;
    if (user == null) return;
    // The user moved on while the camera came.
    final camera = map.getCamera();
    _offsetLat = camera.center.lat - user.position.lat;
    _offsetLng = turn(user.position.lon, camera.center.lon);
    _offsetBearing = turn(user.course ?? camera.bearing, camera.bearing);
    _isTracking = true;
    _startTicker();
  }

  static List<GeoPoint> _traveledLine(TripState state) => [
    ...state.route.geometry.take(
      state.route.segmentAt(state.distanceOnRoute) + 1,
    ),
    state.position,
  ];

  void _moveCamera() {
    final map = MapController.maybeOf(context);
    final user = _shown.value;
    final route = _route;
    _isTracking = false;
    if (map == null) return;
    final move = ++_moves;
    switch (widget.camera) {
      case .following when user != null:
        unawaited(
          map
              .animateCamera(
                .position(
                  center: user.position.toGeographic(),
                  zoom: widget.zoom,
                  bearing: user.course,
                  pitch: widget.pitch,
                  focus: widget.alignment,
                ),
              )
              .then((_) {
                if (mounted && move == _moves) _startTracking(map);
              }),
        );
      case .overview when route != null:
        unawaited(
          map.animateCamera(
            .points(
              [for (final point in route.geometry) point.toGeographic()],
              margin: const .all(40),
              focus: .center,
              bearing: 0,
              pitch: 0,
            ),
          ),
        );
      case _:
        break;
    }
  }

  void _onCameraMoveStart(MapEventCameraMoveStart event) {
    if (event.reason != CameraChangeReason.gesture ||
        widget.camera == NavigationCamera.free) {
      return;
    }
    _moves++;
    _isTracking = false;
    widget.onCameraChanged?.call(.free);
  }

  Future<void> _loadArrow() async {
    final color = _arrowColor = widget.style.routeColor;
    final arrow = await drawArrow(color);
    if (mounted && color == _arrowColor) setState(() => _arrow = arrow);
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return MapChild(
      onCameraMoveStart: _onCameraMoveStart,
      layers: [
        _RouteLineLayer(
          list: _line,
          color: style.routeBorderColor,
          scale: 1.4,
        ),
        _RouteLineLayer(list: _line, color: style.routeColor),
        _RouteLineLayer(list: _traveled, color: style.traveledColor),
        CircleLayer(
          anchor: _belowLabelsAndUser,
          points: _destination,
          radius: const .literal(8),
          color: const .literal(Color(0xFFFFFFFF)),
          strokeWidth: const .literal(4),
          strokeColor: .literal(style.routeBorderColor),
        ),
      ],
      child: switch (_arrow) {
        null => null,
        final arrow => UserArrow(user: _shown, image: arrow),
      },
    );
  }
}

Feature<LineString> _feature(List<GeoPoint> line) => Feature(
  geometry: LineString.from([for (final point in line) point.toGeographic()]),
);

/// Below the labels of the map, or below the arrow if it has none.
const _belowLabelsAndUser = LayerAnchor.belowWhere(_isLabelOrUser);

bool _isLabelOrUser(StyleLayer layer) =>
    layer is SymbolStyleLayer &&
    (layer.textField.toJson() != '' || UserArrow.isLayer(layer));

/// A line with round corners below the labels of the map, which is wider at
/// higher zoom levels.
class const _RouteLineLayer({
  required super.list,
  required final Color color,

  /// Scales the width.
  final double scale = 1,
}) extends Layer<Feature<LineString>> {
  this : super(anchor: _belowLabelsAndUser);

  @override
  StyleLayer createStyleLayer({required String id, required String sourceId}) =>
      LineStyleLayer(
        id: id,
        sourceId: sourceId,
        cap: const .literal(LineCap.round),
        join: const .literal(LineJoin.round),
        color: .literal(color),
        width: Expression.interpolate(
          const .exponential(1.5),
          Expression.zoom(),
          {
            5: .literal(3 * scale),
            14: .literal(6 * scale),
            18: .literal(18 * scale),
          },
        ),
      );

  @override
  bool operator ==(Object other) =>
      super == other &&
      other is _RouteLineLayer &&
      other.color == color &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(super.hashCode, color, scale);
}
