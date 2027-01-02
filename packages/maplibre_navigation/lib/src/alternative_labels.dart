import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/conversions.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// The time differences of [alternatives], each beside its line. A tap calls
/// [onTap].
class const AlternativeLabels({
  required final List<RouteAlternative> alternatives,
  required final ValueChanged<RouteAlternative> onTap,
  required final NavigationStyle style,
  required final NavigationLabels labels,
  super.key,

  /// Where the label of an alternative is.
  final GeoPoint Function(RouteAlternative alternative) placeOf = placeAtFork,
}) extends StatelessWidget {
  static const _size = Size(112, 48);

  @override
  Widget build(BuildContext context) => WidgetLayer(
    allowInteraction: true,
    markers: [
      for (final alternative in alternatives)
        Marker(
          point: placeOf(alternative).toGeographic(),
          size: _size,
          child: _buildLabel(alternative),
        ),
    ],
  );

  /// Close to the fork, to see it while the camera follows the user, but not on
  /// a road that another alternative has too.
  static GeoPoint placeAtFork(RouteAlternative alternative) {
    final RouteAlternative(:route, :separateDistance) = alternative;
    final left = route.distance - separateDistance;
    return route.positionAt(separateDistance + min(left / 3, 300));
  }

  Widget _buildLabel(RouteAlternative alternative) => Semantics(
    button: true,
    label: labels.alternative(alternative.timeDifference),
    excludeSemantics: true,
    onTap: () => onTap(alternative),
    child: GestureDetector(
      behavior: .opaque,
      onTap: () => onTap(alternative),
      child: MediaQuery.withNoTextScaling(
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: style.surfaceColor,
              borderRadius: .circular(12),
              border: .all(color: style.alternativeColor, width: 2),
            ),
            child: Padding(
              padding: const .symmetric(horizontal: 8, vertical: 3),
              child: Text(
                labels.timeDifference(alternative.timeDifference),
                maxLines: 1,
                overflow: .ellipsis,
                style: style.text(
                  style.onSurfaceColor,
                  size: 13,
                  weight: .w600,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
