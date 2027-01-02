import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/conversions.dart';
import 'package:maplibre_navigation/src/navigation_view.dart';
import 'package:maplibre_navigation/src/route_selection_layer.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// The whole screen before a trip: a map with all [routes], and a [RouteList]
/// to choose one and to start. Show a [NavigationView] after that.
///
/// To change more than the [panel] and the [mapStyle], use a
/// [RouteSelectionLayer] in your own [MapLibreMap].
///
/// {@category Map}
class const RoutePreview({
  /// The routes to the same destination, with the best one first. There must be
  /// one at least.
  required final List<NavigationRoute> routes,

  /// The style of the map.
  required final MapStyle mapStyle,

  /// Called with the route that the user starts, and with the others for
  /// [NavigationController.start].
  required final void Function(
    NavigationRoute route,
    List<NavigationRoute> alternatives,
  )
  onStart,
  super.key,

  /// Called when the user selects another route, for example to load its
  /// [elevations].
  final ValueChanged<NavigationRoute>? onSelected,

  /// The elevations of the selected route, or null to leave them out.
  final ElevationProfile? elevations,

  /// The special roads that each route gets a note about, see
  /// [RouteList.notes].
  final List<RouteSectionType> notes = RouteList.defaultNotes,

  /// The list of the routes, at the bottom or the left.
  final PartDesign<RoutePreviewData> panel = const .standard(),

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),

  /// Further widgets and layers of the map, above the routes.
  final List<Widget> mapChildren = const [],
}) extends StatefulWidget {
  this : assert(routes.length > 0, 'There must be a route');

  @override
  State<RoutePreview> createState() => _RoutePreviewState();
}

/// What a panel of your own in a [RoutePreview] can show and do.
///
/// {@category Map}
@immutable
class const RoutePreviewData({
  /// All routes.
  required final List<NavigationRoute> routes,

  /// The route that stands out on the map.
  required final NavigationRoute selected,

  /// Selects one of the [routes].
  required final ValueChanged<NavigationRoute> onSelected,

  /// Starts the trip on the [selected] route.
  required final VoidCallback onStart,

  /// The elevations of the [selected] route, if the app passed them.
  required final ElevationProfile? elevations,

  /// The colors and text styles.
  required final NavigationStyle style,

  /// The texts, and the format of distances and times.
  required final NavigationLabels labels,
}) {
  /// The other routes, with how much longer they take than the [selected] one.
  List<RouteAlternative> get alternatives => RouteAlternative.of(selected, [
    for (final route in routes)
      if (route != selected) route,
  ]);
}

class _RoutePreviewState extends State<RoutePreview> {
  static const _margin = 12.0;

  /// The width of the panel if it is beside the routes.
  static const _panelWidth = 380.0;

  final GlobalKey _panelKey = GlobalKey();
  Size _panelSize = .zero;
  int _index = 0;
  MapController? _map;

  /// Whether the user moved the map.
  bool _isMoved = false;

  NavigationRoute get _selected => widget.routes[_index];

  @override
  void didUpdateWidget(RoutePreview old) {
    super.didUpdateWidget(old);
    final routes = widget.routes;
    if (listEquals(routes, old.routes)) return;
    // The same routes with other data, such as traffic.
    final isSame =
        routes.length == old.routes.length &&
        [
          for (final (index, route) in routes.indexed)
            route.hasLineOf(old.routes[index]),
        ].every((isSame) => isSame);
    if (isSame) return;
    _index = 0;
    _isMoved = false;
    unawaited(_showRoutes());
  }

  void _select(NavigationRoute route) {
    final index = widget.routes.indexOf(route);
    if (index < 0 || index == _index) return;
    setState(() => _index = index);
    widget.onSelected?.call(route);
  }

  void _start() => widget.onStart(_selected, [
    for (final route in widget.routes)
      if (route != _selected) route,
  ]);

  CameraUpdate get _allRoutes => .points([
    for (final route in widget.routes)
      for (final point in route.geometry) point.toGeographic(),
  ], margin: const .all(40));

  Future<void> _showRoutes() async {
    if (!_isMoved) await _map?.animateCamera(_allRoutes);
  }

  /// Keeps the routes beside the panel, whatever its size is.
  void _measurePanel() =>
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final size = _panelKey.currentContext?.size;
        if (!mounted || size == null || size == _panelSize) return;
        setState(() => _panelSize = size);
        // The map gets its new padding with the next frame.
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) await _showRoutes();
      });

  @override
  Widget build(BuildContext context) {
    _measurePanel();
    final RoutePreview(:style, :labels, :routes, :elevations) = widget;
    final data = RoutePreviewData(
      routes: routes,
      selected: _selected,
      onSelected: _select,
      onStart: _start,
      elevations: elevations,
      style: style,
      labels: labels,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final safeArea = MediaQuery.paddingOf(context);
        final isWide = NavigationOverlay.isWide(size);
        final covered =
            safeArea +
            (isWide
                ? .only(left: _panelSize.width + _margin)
                : .only(bottom: _panelSize.height + _margin));
        return Stack(
          children: [
            MapLibreMap(
              options: MapOptions(
                style: widget.mapStyle,
                padding: covered,
                initCamera: _allRoutes,
              ),
              onMapCreated: (map) {
                _map = map;
                unawaited(_showRoutes());
              },
              children: [
                MapChild(
                  onCameraMoveStart: (event) {
                    if (event.reason == .gesture) _isMoved = true;
                  },
                  child: const SizedBox.shrink(),
                ),
                RouteSelectionLayer(
                  routes: routes,
                  selected: _selected,
                  onSelected: _select,
                  style: style,
                  labels: labels,
                ),
                ...widget.mapChildren,
                SourceAttribution(
                  backgroundColor: style.surfaceColor,
                  iconColor: style.onSurfaceColor,
                  textStyle: style.text(style.onSurfaceColor, size: 12),
                  padding: .only(
                    right: 10,
                    bottom: covered.bottom - safeArea.bottom + 10,
                  ),
                ),
              ],
            ),
            Positioned(
              left: safeArea.left + _margin,
              bottom: safeArea.bottom + _margin,
              width: isWide
                  ? _panelWidth
                  : size.width - safeArea.horizontal - 2 * _margin,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: max(
                    0,
                    (size.height - safeArea.vertical - 2 * _margin) *
                        (isWide ? 1 : 0.6),
                  ),
                ),
                child: NotificationListener<SizeChangedLayoutNotification>(
                  onNotification: (_) {
                    _measurePanel();
                    return true;
                  },
                  child: SizeChangedLayoutNotifier(
                    child: KeyedSubtree(
                      key: _panelKey,
                      child: switch (widget.panel) {
                        StandardDesign() => RouteList(
                          routes: routes,
                          selected: _selected,
                          onSelected: _select,
                          onStart: _start,
                          elevations: elevations,
                          notes: widget.notes,
                          style: style,
                          labels: labels,
                        ),
                        CustomDesign(:final builder) => builder(context, data),
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
