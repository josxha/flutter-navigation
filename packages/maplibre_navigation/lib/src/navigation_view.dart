import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/conversions.dart';
import 'package:maplibre_navigation/src/navigation_layer.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// The whole screen of a navigation: a map with the route and the user, below
/// a [NavigationOverlay].
///
/// To change more of the map than its [mapStyle], use a [NavigationLayer] in
/// your own [MapLibreMap].
class const NavigationView({
  /// The trip to show. Start it with [NavigationController.start].
  required final NavigationController controller,

  /// The style of the map.
  required final MapStyle mapStyle,

  super.key,

  /// Called when the user ends the navigation. Without it, there is no button
  /// for that.
  final VoidCallback? onEnd,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),

  /// The zoom while following, close to the next maneuver.
  final double zoom = 17,

  /// How far the camera zooms out while the next maneuver is farther away. Use
  /// the same value as [zoom] to not change it.
  final double minZoom = 15,

  /// The pitch in degrees while following.
  final double pitch = 50,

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

  double get _zoom => widget.zoom + _zoomed;

  void _setCamera(NavigationCamera camera) => setState(() => _camera = camera);

  void _zoomBy(double levels) {
    if (_camera == .following) {
      final zoom = (_zoom + levels).clamp(_minZoom, _maxZoom);
      return setState(() => _zoomed = zoom - widget.zoom);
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
      );
      return Stack(
        children: [
          MapLibreMap(
            options: MapOptions(
              style: widget.mapStyle,
              padding: covered,
              initCamera: switch (widget.controller.state?.position ??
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
                style: widget.style,
                zoom: _zoom,
                minZoom: widget.minZoom + _zoomed,
                pitch: widget.pitch,
              ),
              ...widget.mapChildren,
              // The attribution adds the safe area itself.
              SourceAttribution(
                backgroundColor: widget.style.surfaceColor,
                iconColor: widget.style.onSurfaceColor,
                textStyle: widget.style.text(
                  widget.style.onSurfaceColor,
                  size: 12,
                ),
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
              style: widget.style,
              labels: widget.labels,
            ),
          ),
        ],
      );
    },
  );
}
