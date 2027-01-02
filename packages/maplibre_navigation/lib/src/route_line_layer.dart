import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/conversions.dart';
import 'package:maplibre_navigation/src/user_arrow.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// [line] for a layer of the map.
Feature<LineString> lineFeature(List<GeoPoint> line) => Feature(
  geometry: LineString.from([for (final point in line) point.toGeographic()]),
);

/// Below the labels of the map, or below the arrow if it has none.
const belowLabelsAndUser = LayerAnchor.belowWhere(_isLabelOrUser);

bool _isLabelOrUser(StyleLayer layer) =>
    layer is SymbolStyleLayer &&
    (layer.textField.toJson() != '' || UserArrow.isLayer(layer));

/// A line with round corners below the labels of the map, which is wider at
/// higher zoom levels.
class const RouteLineLayer({
  required super.list,
  required final Color color,

  /// Scales the width.
  final double scale = 1,
  super.minZoom,
  super.onClick,
}) extends Layer<Feature<LineString>> {
  this : super(anchor: belowLabelsAndUser);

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
      other is RouteLineLayer &&
      other.color == color &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(super.hashCode, color, scale);
}
