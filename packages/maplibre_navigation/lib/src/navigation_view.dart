import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/camera_zoom.dart';
import 'package:maplibre_navigation/src/conversions.dart';
import 'package:maplibre_navigation/src/navigation_layer.dart';
import 'package:maplibre_navigation/src/tunnel_design.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// The whole screen of a navigation: a map with the route and the user, below
/// a [NavigationOverlay].
///
/// To change more of the map than its [mapStyle], use a [NavigationLayer] in
/// your own [MapLibreMap].
///
/// {@category Map}
class const NavigationView({
  /// The trip to show. Start it with [NavigationController.start], or with
  /// [NavigationController.startFreeDrive] without a route.
  required final NavigationController controller,

  /// The style of the map.
  required final MapStyle mapStyle,

  super.key,

  /// Called when the user ends the navigation. Without it, there is no button
  /// for that.
  final VoidCallback? onEnd,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// Another look while the user is in a tunnel. Null to keep the [style] and
  /// the [mapStyle].
  final TunnelDesign? tunnelDesign,

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),

  /// The zoom while following.
  final CameraZoom zoom = const .dynamic(),

  /// The pitch in degrees while following.
  final double pitch = 50,

  /// Where the user is in the visible area of the map while following.
  final Alignment alignment = const Alignment(0, 0.6),

  /// How long the camera is behind the user in a turn, see
  /// [NavigationLayer.turnDelay].
  final Duration turnDelay = const Duration(milliseconds: 800),

  /// Called with the alternative that the user taps, see
  /// [NavigationLayer.onAlternativeTap].
  final ValueChanged<RouteAlternative>? onAlternativeTap,

  /// The parts to leave out.
  final Set<NavigationPart> hidden = const {},

  /// Widgets of your own in place of those of this package.
  final NavigationDesign design = const NavigationDesign(),

  /// Further widgets and layers of the map, above the route.
  final List<Widget> mapChildren = const [],
}) extends StatefulWidget {
  @override
  State<NavigationView> createState() => _NavigationViewState();
}

/// The limits of the zoom buttons while following.
const double _minZoom = 10;
const double _maxZoom = 20;

class _NavigationViewState extends State<NavigationView> {
  NavigationCamera _camera = .following;
  MapController? _map;

  /// How many levels the user zoomed in while following.
  double _zoomed = 0;

  late bool _isFreeDrive = widget.controller.isFreeDrive;
  late bool _isInTunnel = _checkTunnel();

  bool _checkTunnel() {
    final NavigationView(:tunnelDesign, :controller) = widget;
    final state = controller.state;
    if (tunnelDesign == null || state == null || controller.tunnel == null) {
      return false;
    }
    final (:start, :end) = state.route.stretchAt(
      state.distanceOnRoute,
      .tunnel,
    )!;
    return end - start >= tunnelDesign.minLength;
  }

  NavigationStyle get _style =>
      (_isInTunnel ? widget.tunnelDesign?.style : null) ?? widget.style;

  MapStyle get _mapStyle =>
      (_isInTunnel ? widget.tunnelDesign?.mapStyle : null) ?? widget.mapStyle;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTrip);
  }

  @override
  void didUpdateWidget(NavigationView old) {
    super.didUpdateWidget(old);
    _isInTunnel = _checkTunnel();
    if (widget.controller == old.controller) return;
    old.controller.removeListener(_onTrip);
    widget.controller.addListener(_onTrip);
    _isFreeDrive = widget.controller.isFreeDrive;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTrip);
    super.dispose();
  }

  void _onTrip() {
    // The overlay covers less of the map without a route.
    final isFreeDrive = widget.controller.isFreeDrive;
    final isInTunnel = _checkTunnel();
    if (isFreeDrive == _isFreeDrive && isInTunnel == _isInTunnel) return;
    setState(() {
      _isFreeDrive = isFreeDrive;
      _isInTunnel = isInTunnel;
    });
  }

  void _setCamera(NavigationCamera camera) => setState(() => _camera = camera);

  void _zoomBy(double levels) {
    if (_camera == .following) {
      final zoom = widget.zoom.zoomFor(
        widget.controller.state,
        speed: widget.controller.speed,
      );
      return setState(
        () => _zoomed =
            ((zoom + _zoomed).clamp(_minZoom, _maxZoom) + levels).clamp(
              _minZoom,
              _maxZoom,
            ) -
            zoom,
      );
    }
    final map = _map;
    if (map == null) return;
    // The whole route doesn't stay in view.
    _setCamera(.free);
    unawaited(
      map.animateCamera(.position(zoom: map.getCamera().zoom + levels)),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final covered = NavigationOverlay.coveredBy(
        constraints.biggest,
        safeArea: MediaQuery.paddingOf(context),
        hidden: widget.hidden,
        design: widget.design,
        isFreeDrive: _isFreeDrive,
      );
      return Stack(
        children: [
          MapLibreMap(
            options: MapOptions(
              style: _mapStyle,
              padding: covered,
              initCamera: switch (widget.controller.state?.position ??
                  widget.controller.location?.position ??
                  widget.controller.route?.geometry.first) {
                null => null,
                final start => .position(
                  center: start.toGeographic(),
                  zoom: 15,
                ),
              },
            ),
            onMapCreated: (map) => _map = map,
            children: [
              NavigationLayer(
                controller: widget.controller,
                camera: _camera,
                onCameraChanged: _setCamera,
                style: _style,
                labels: widget.labels,
                zoom: widget.zoom.closerBy(
                  _zoomed,
                  min: _minZoom,
                  max: _maxZoom,
                ),
                onAlternativeTap: widget.onAlternativeTap,
                pitch: widget.pitch,
                alignment: widget.alignment,
                turnDelay: widget.turnDelay,
                hidden: widget.hidden,
              ),
              ...widget.mapChildren,
              // The attribution adds the safe area itself.
              SourceAttribution(
                backgroundColor: _style.surfaceColor,
                iconColor: _style.onSurfaceColor,
                textStyle: _style.text(_style.onSurfaceColor, size: 12),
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
          Positioned.fill(
            child: NavigationOverlay(
              controller: widget.controller,
              isFollowing: _camera == .following,
              onFollowingChanged: (isFollowing) =>
                  _setCamera(isFollowing ? .following : .overview),
              onZoom: _zoomBy,
              onEnd: widget.onEnd,
              style: _style,
              labels: widget.labels,
              hidden: widget.hidden,
              design: widget.design,
            ),
          ),
        ],
      );
    },
  );
}
