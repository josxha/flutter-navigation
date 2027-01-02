import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/alternative_labels.dart';
import 'package:maplibre_navigation/src/route_line_layer.dart';
import 'package:maplibre_navigation/src/traffic_lines.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// Shows [routes] on a [MapLibreMap], to choose one of them before the trip.
/// Use it in [MapLibreMap.children].
///
/// The other routes have a label with how much longer or shorter they take than
/// the [selected] one. A tap on the label or the line selects the route.
///
/// {@category Map}
class const RouteSelectionLayer({
  /// The routes to the same destination, such as those of
  /// [RoutingService.requestRoutes].
  required final List<NavigationRoute> routes,

  /// The route of [routes] that stands out.
  required final NavigationRoute selected,

  /// Called with the route that the user taps.
  required final ValueChanged<NavigationRoute> onSelected,
  super.key,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts.
  final NavigationLabels labels = const NavigationLabels(),

  /// Whether the selected route shows its traffic.
  final bool showsTraffic = true,
}) extends StatefulWidget {
  @override
  State<RouteSelectionLayer> createState() => _RouteSelectionLayerState();
}

class _RouteSelectionLayerState extends State<RouteSelectionLayer> {
  late List<RouteAlternative> _alternatives;
  late List<Feature<LineString>> _alternativeLines;
  late List<Feature<LineString>> _line;
  late Map<Congestion, List<Feature<LineString>>> _traffic;
  late Map<RouteAlternative, GeoPoint> _places;

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(RouteSelectionLayer old) {
    super.didUpdateWidget(old);
    if (!listEquals(widget.routes, old.routes) ||
        widget.selected != old.selected) {
      _update();
    }
  }

  void _update() {
    final RouteSelectionLayer(:routes, :selected) = widget;
    _alternatives = RouteAlternative.of(selected, [
      for (final route in routes)
        if (route != selected) route,
    ]);
    _alternativeLines = [
      for (final alternative in _alternatives)
        lineFeature(alternative.lineFromFork),
    ];
    _line = [lineFeature(selected.geometry)];
    _traffic = {
      for (final MapEntry(:key, :value) in createTrafficLines(selected).entries)
        key: [for (final line in value) lineFeature(line)],
    };
    _places = {
      for (final alternative in _alternatives)
        alternative: farthestPlace(alternative.route, [
          selected,
          for (final other in _alternatives)
            if (other != alternative) other.route,
        ]),
    };
  }

  void _select(RouteAlternative alternative) =>
      widget.onSelected(alternative.route);

  @override
  Widget build(BuildContext context) {
    final RouteSelectionLayer(:style, :labels, :showsTraffic) = widget;
    return MapChild(
      layers: [
        RouteLineLayer(
          list: _alternativeLines,
          color: style.alternativeColor,
          onClick: (event) {
            final alternative = _alternatives.elementAtOrNull(event.index);
            if (alternative == null) return;
            event.stopPropagation();
            _select(alternative);
          },
        ),
        RouteLineLayer(
          list: _line,
          color: style.routeBorderColor,
          scale: 1.4,
        ),
        RouteLineLayer(list: _line, color: style.routeColor),
        for (final (congestion, color) in [
          (Congestion.moderate, style.moderateTrafficColor),
          (Congestion.heavy, style.heavyTrafficColor),
          (Congestion.severe, style.severeTrafficColor),
        ])
          RouteLineLayer(
            list: showsTraffic ? _traffic[congestion] ?? const [] : const [],
            color: color,
          ),
      ],
      child: AlternativeLabels(
        alternatives: _alternatives,
        placeOf: (alternative) => _places[alternative]!,
        onTap: _select,
        style: style,
        labels: labels,
      ),
    );
  }
}

/// The place on [route] that is farthest from all [others], so that its label
/// is on no other line.
GeoPoint farthestPlace(NavigationRoute route, List<NavigationRoute> others) {
  const places = 60;
  List<GeoPoint> sample(NavigationRoute route) => [
    for (var i = 1; i < places; i++)
      route.positionAt(route.distance * i / places),
  ];
  final around = [for (final other in others) ...sample(other)];
  var best = route.positionAt(route.distance / 2);
  var bestDistance = 0.0;
  for (final place in sample(route)) {
    final distance = around
        .map(place.distanceTo)
        .fold(double.infinity, min<double>);
    if (distance.isFinite && distance > bestDistance) {
      (best, bestDistance) = (place, distance);
    }
  }
  return best;
}
