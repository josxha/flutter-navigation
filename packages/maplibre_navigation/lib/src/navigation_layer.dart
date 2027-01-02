import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/alternative_labels.dart';
import 'package:maplibre_navigation/src/camera_zoom.dart';
import 'package:maplibre_navigation/src/conversions.dart';
import 'package:maplibre_navigation/src/traffic_control_icon.dart';
import 'package:maplibre_navigation/src/traffic_lines.dart';
import 'package:maplibre_navigation/src/turn_arrow.dart';
import 'package:maplibre_navigation/src/user_arrow.dart';
import 'package:maplibre_navigation/src/user_motion.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// What the camera of a [NavigationLayer] shows.
///
/// {@category Map}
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
///
/// {@category Map}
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
  final CameraZoom zoom = const .dynamic(),

  /// The pitch in degrees while following.
  final double pitch = 50,

  /// Where the user is in the visible area of the map while following.
  final Alignment alignment = const Alignment(0, 0.6),

  /// The texts on the map.
  final NavigationLabels labels = const NavigationLabels(),

  /// Called with the alternative that the user taps, for example to ask before
  /// the change. By default, it is [NavigationController.chooseAlternative].
  final ValueChanged<RouteAlternative>? onAlternativeTap,

  /// The parts to leave out. Only those on the map count here.
  final Set<NavigationPart> hidden = const {},
}) extends StatefulWidget {
  @override
  State<NavigationLayer> createState() => _NavigationLayerState();
}

class _NavigationLayerState extends State<NavigationLayer>
    with SingleTickerProviderStateMixin {
  /// The usual time between two locations, for a steady movement.
  static const _glideSeconds = 1.0;

  /// How many points the end of the traveled line has at most.
  static const _traveledChunk = 200;

  /// How fast the camera catches up with the user when it starts to track.
  static const _catchUpSeconds = 0.25;

  /// How fast the tracking camera changes its zoom.
  static const _zoomSeconds = 0.8;

  /// The route that [_line] shows.
  NavigationRoute? _route;
  List<Feature<LineString>> _line = const [];
  List<Feature<Point>> _stops = const [];
  Map<Congestion, List<Feature<LineString>>> _traffic = const {};

  /// The line that the user has done. It can be long, so only its end changes
  /// with each location.
  List<Feature<LineString>> _traveled = const [];
  List<Feature<LineString>> _traveledEnd = const [];

  /// How many points of the route [_traveled] has.
  int _traveledPoints = 0;

  /// The arrow at the next maneuver, and the step that it is for.
  List<Feature<LineString>> _turnArrow = const [];
  int? _turnArrowStep;

  /// The other routes, and their lines.
  List<RouteAlternative> _alternatives = const [];
  List<Feature<LineString>> _alternativeLines = const [];

  /// The traffic lights and signs ahead, those that the map shows, and the
  /// places and icons for them.
  List<TrafficControl> _trafficControls = const [];
  List<TrafficControl> _shownTrafficControls = const [];
  Map<TrafficControlType, List<Feature<Point>>> _trafficControlPoints =
      const {};
  Map<TrafficControlType, Uint8List> _trafficControlIcons = const {};

  TripState? _current;

  /// The location that the user is moving to without a route.
  DeviceLocation? _freeLocation;

  /// The accuracy that the circle around the user shows.
  double? _accuracy;

  /// Whether the camera arrived at the user and moves along.
  bool _isTracking = false;

  /// Counts the camera moves, so that only the latest one starts to track.
  int _moves = 0;
  Uint8List? _arrow;
  Color? _arrowColor;

  UserMotion _motion = UserMotion();

  /// The user as the map shows it.
  final _shown = ValueNotifier<UserPose?>(null);

  /// How far [_shown] is on the way to [_current], from 0 to 1.
  double _progress = 1;

  /// Runs until the user and the camera arrived.
  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastTick = .zero;

  /// How much the tracking camera is still away from its target.
  double _offsetLat = 0;
  double _offsetLng = 0;
  double _offsetBearing = 0;
  double _trackedZoom = 0;
  double _offsetPitch = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTrip);
    _readTrip();
    unawaited(_loadArrow());
    unawaited(_loadTrafficControlIcons());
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
      _reset();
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

  /// Whether [route] is another way, and not the same with new traffic.
  bool _isNewRoute(NavigationRoute? route) =>
      route == null ? _route != null : !route.hasLineOf(_route);

  void _onTrip() {
    final hadLocation = _shown.value != null;
    final route = _route;
    setState(_readTrip);
    final isNewRoute = _isNewRoute(route);
    if ((!hadLocation && _shown.value != null) ||
        (isNewRoute && widget.camera == .overview)) {
      _moveCamera();
    }
  }

  void _readTrip() {
    final controller = widget.controller;
    final route = controller.route;
    // The same way with other times or traffic keeps what depends on the way.
    final isNewRoute = _isNewRoute(route);
    if (isNewRoute || route != _route) {
      _route = route;
      _traffic = {
        if (route != null)
          for (final MapEntry(:key, :value) in createTrafficLines(
            route,
          ).entries)
            key: [for (final line in value) _feature(line)],
      };
    }
    if (isNewRoute) {
      _current = null;
      _traveled = _traveledEnd = const [];
      _traveledPoints = 0;
      _turnArrow = const [];
      _turnArrowStep = null;
      _line = route == null ? const [] : [_feature(route.geometry)];
      _stops = [
        if (route != null) ...[
          for (final Waypoint(:index, :isStop) in route.waypoints)
            if (isStop && index > 0 && index < route.geometry.length - 1)
              Feature(geometry: Point(route.geometry[index].toGeographic())),
          Feature(geometry: Point(route.geometry.last.toGeographic())),
        ],
      ];
    }
    final alternatives = controller.alternatives;
    if (!listEquals(alternatives, _alternatives)) {
      _alternatives = alternatives;
      _alternativeLines = [
        for (final alternative in alternatives)
          _feature(alternative.lineFromFork),
      ];
    }
    final controls = controller.trafficControls;
    // The user is still gliding to a control that the location has passed.
    final passed = _trafficControls.length - controls.length;
    final shown =
        !isNewRoute &&
            passed > 0 &&
            listEquals(_trafficControls.sublist(passed), controls)
        ? _trafficControls
        : controls;
    _trafficControls = controls;
    if (isNewRoute || !listEquals(shown, _shownTrafficControls)) {
      _shownTrafficControls = shown;
      _trafficControlPoints = {
        for (final type in TrafficControlType.values)
          type: [
            if (route != null)
              for (final control in shown)
                if (control.type == type)
                  Feature(
                    geometry: Point(
                      route.positionAt(control.distance).toGeographic(),
                    ),
                  ),
          ],
      };
    }
    final state = controller.state;
    final isNewAccuracy = controller.accuracy != _accuracy;
    _accuracy = controller.accuracy;
    if (state == null) {
      final location = controller.isFreeDrive ? controller.location : null;
      if (location == null) return _reset();
      if (isNewAccuracy || !identical(location, _freeLocation)) {
        _moveFreely(location);
      }
      return;
    }
    if (state == _current && !isNewAccuracy) return;
    final previous = _current;
    _current = state;
    // The user is still gliding from the previous place to the current one.
    if (previous != null && previous.status != .offRoute) {
      _showTraveled(previous);
    }
    final step = state.status == .onRoute ? state.stepIndex : null;
    if (step != _turnArrowStep) {
      _turnArrowStep = step;
      _turnArrow = [
        if (step != null)
          for (final line in createTurnArrow(state.route, step)) _feature(line),
      ];
    }
    _moveUser(state);
  }

  /// Forgets the user, so that the next trip starts where it is.
  void _reset() {
    _current = null;
    _turnArrow = const [];
    _turnArrowStep = null;
    _freeLocation = null;
    _motion = UserMotion();
    _progress = 1;
    _isTracking = false;
    // The first move is still to come if it is 0.
    if (_moves > 0) _moves++;
    _shown.value = null;
  }

  void _moveUser(TripState state) {
    _motion.moveTo(
      state,
      shown: _shown.value,
      progress: _progress,
      accuracy: _accuracy,
    );
    _startMotion();
  }

  void _moveFreely(DeviceLocation location) {
    _freeLocation = location;
    _motion.moveToPosition(
      location.position,
      shown: _shown.value,
      course: widget.controller.course,
      accuracy: _accuracy,
    );
    _startMotion();
  }

  void _startMotion() {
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

  /// The zoom while following.
  double get _zoom =>
      widget.zoom.zoomFor(_current, speed: widget.controller.speed);

  /// Moves the camera with the user. Returns whether it has arrived.
  bool _trackUser(double seconds) {
    final user = _shown.value;
    final map = MapController.maybeOf(context);
    if (user == null || map == null) return true;
    final left = exp(-seconds / _catchUpSeconds);
    _offsetLat *= left;
    _offsetLng *= left;
    _offsetBearing *= left;
    _offsetPitch *= left;
    final zoom = _zoom;
    _trackedZoom = zoom + (_trackedZoom - zoom) * exp(-seconds / _zoomSeconds);
    final course = user.course;
    unawaited(
      map.moveCamera(
        .position(
          center: Geographic(
            lon: user.position.lon + _offsetLng,
            lat: user.position.lat + _offsetLat,
          ),
          bearing: course == null ? null : course + _offsetBearing,
          zoom: _trackedZoom,
          pitch: widget.pitch + _offsetPitch,
          focus: widget.alignment,
        ),
      ),
    );
    return max(_offsetLat.abs(), _offsetLng.abs()) < 1e-7 &&
        (_trackedZoom - zoom).abs() < 0.001 &&
        max(_offsetBearing.abs(), _offsetPitch.abs()) < 0.1;
  }

  void _startTracking(MapController map) {
    final user = _shown.value;
    if (user == null) return;
    // The user moved on while the camera came, and a tap on the map stops it on
    // its way.
    final camera = map.getCamera();
    _offsetLat = camera.center.lat - user.position.lat;
    _offsetLng = turn(user.position.lon, camera.center.lon);
    _offsetBearing = turn(user.course ?? camera.bearing, camera.bearing);
    _trackedZoom = camera.zoom;
    _offsetPitch = camera.pitch - widget.pitch;
    _isTracking = true;
    _startTicker();
  }

  void _showTraveled(TripState state) {
    final geometry = state.route.geometry;
    final count = state.route.segmentAt(state.distanceOnRoute) + 1;
    final done = count - count % _traveledChunk;
    if (done != _traveledPoints) {
      _traveledPoints = done;
      _traveled = [if (done > 1) _feature(geometry.sublist(0, done))];
    }
    _traveledEnd = [
      _feature([
        ...geometry.getRange(max(0, done - 1), count),
        state.position,
      ]),
    ];
  }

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
                  zoom: _zoom,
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

  void _onAlternativeTap(RouteAlternative alternative) =>
      (widget.onAlternativeTap ?? widget.controller.chooseAlternative)(
        alternative,
      );

  Future<void> _loadArrow() async {
    final color = _arrowColor = widget.style.routeColor;
    final arrow = await drawArrow(color);
    if (mounted && color == _arrowColor) setState(() => _arrow = arrow);
  }

  Future<void> _loadTrafficControlIcons() async {
    final icons = <TrafficControlType, Uint8List>{};
    for (final type in TrafficControlType.values) {
      icons[type] = await drawTrafficControl(type);
    }
    if (mounted) setState(() => _trafficControlIcons = icons);
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final showsTraveled = !widget.hidden.contains(NavigationPart.traveledRoute);
    final turnArrow = widget.hidden.contains(NavigationPart.turnArrow)
        ? const <Feature<LineString>>[]
        : _turnArrow;
    final showsTraffic = !widget.hidden.contains(NavigationPart.traffic);
    final showsAlternatives = !widget.hidden.contains(
      NavigationPart.alternatives,
    );
    return MapChild(
      onCameraMoveStart: _onCameraMoveStart,
      layers: [
        _RouteLineLayer(
          list: showsAlternatives ? _alternativeLines : const [],
          color: style.alternativeColor,
          onClick: (event) {
            final alternative = _alternatives.elementAtOrNull(event.index);
            if (alternative == null) return;
            event.stopPropagation();
            _onAlternativeTap(alternative);
          },
        ),
        _RouteLineLayer(
          list: _line,
          color: style.routeBorderColor,
          scale: 1.4,
        ),
        _RouteLineLayer(list: _line, color: style.routeColor),
        for (final (congestion, color) in [
          (Congestion.moderate, style.moderateTrafficColor),
          (Congestion.heavy, style.heavyTrafficColor),
          (Congestion.severe, style.severeTrafficColor),
        ])
          _RouteLineLayer(
            list: showsTraffic ? _traffic[congestion] ?? const [] : const [],
            color: color,
          ),
        _RouteLineLayer(
          list: showsTraveled ? _traveled : const [],
          color: style.traveledColor,
        ),
        _RouteLineLayer(
          list: showsTraveled ? _traveledEnd : const [],
          color: style.traveledColor,
        ),
        _RouteLineLayer(
          list: turnArrow,
          color: style.routeBorderColor,
          scale: 0.8,
          minZoom: _turnArrowMinZoom,
        ),
        _RouteLineLayer(
          list: turnArrow,
          color: style.turnArrowColor,
          scale: 0.5,
          minZoom: _turnArrowMinZoom,
        ),
        CircleLayer(
          anchor: _belowLabelsAndUser,
          points: _stops,
          radius: const .literal(8),
          color: const .literal(Color(0xFFFFFFFF)),
          strokeWidth: const .literal(4),
          strokeColor: .literal(style.routeBorderColor),
        ),
        for (final MapEntry(key: type, value: icon)
            in _trafficControlIcons.entries)
          MarkerLayer(
            anchor: const .belowWhere(UserArrow.isLayer),
            minZoom: 13.5,
            points: widget.hidden.contains(NavigationPart.trafficControls)
                ? const []
                : _trafficControlPoints[type] ?? const [],
            icon: .bytes(icon, pixelRatio: trafficControlPixelRatio),
            iconSize: Expression.interpolate(
              const .linear(),
              Expression.zoom(),
              const {14: .literal(0.6), 17: .literal(1)},
            ),
            // Above the road, to see the route below it.
            iconAnchor: const .literal(.bottom),
            iconAllowOverlap: const .literal(true),
            iconIgnorePlacement: const .literal(true),
          ),
      ],
      child: Stack(
        children: [
          if (_arrow case final arrow?
              when !widget.hidden.contains(NavigationPart.user))
            UserArrow(
              user: _shown,
              image: arrow,
              accuracyColor: widget.hidden.contains(NavigationPart.accuracy)
                  ? null
                  : style.routeColor.withValues(alpha: 0.15),
            ),
          if (showsAlternatives && _alternatives.isNotEmpty)
            AlternativeLabels(
              alternatives: _alternatives,
              onTap: _onAlternativeTap,
              style: style,
              labels: widget.labels,
            ),
        ],
      ),
    );
  }
}

/// The arrow is too small to see below it.
const double _turnArrowMinZoom = 14;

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
  super.minZoom,
  super.onClick,
}) extends Layer<Feature<LineString>> {
  this : super(anchor: _belowLabelsAndUser);

  @override
  StyleLayer createStyleLayer({required String id, required String sourceId}) =>
      LineStyleLayer(
        id: id,
        sourceId: sourceId,
        minZoom: minZoom,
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
