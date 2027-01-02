import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';

/// The speed of the user, in another color above the speed limit.
///
/// {@category Widgets}
class const Speedometer({
  /// The speed in meters per second.
  required final double speed,

  super.key,

  /// The speed limit of the road, if it is known.
  final MaximumSpeed? speedLimit,

  /// The colors and text styles.
  final NavigationStyle style = const NavigationStyle(),

  /// The texts, and the unit of the speed.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatelessWidget {
  /// The size of the widget.
  static const size = Size(56, 52);

  @override
  Widget build(BuildContext context) {
    final number = labels.speed(speed);
    final isSpeeding = switch (speedLimit) {
      null => false,
      // The numbers that the user sees, as the exact values can differ.
      final limit => number > labels.speed(limit.metersPerSecond),
    };
    final color = isSpeeding ? style.speedingColor : style.onSurfaceColor;
    return Semantics(
      container: true,
      label: '${labels.yourSpeed} $number ${labels.speedSymbol}',
      excludeSemantics: true,
      // It has one size like the sign above it, so its text doesn't scale.
      child: MediaQuery.withNoTextScaling(
        child: Container(
          width: size.width,
          height: size.height,
          alignment: .center,
          decoration: BoxDecoration(
            color: style.surfaceColor,
            borderRadius: .circular(12),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 6),
            ],
          ),
          child: Column(
            mainAxisSize: .min,
            children: [
              Text(
                '$number',
                style: style
                    .text(color, size: 22, weight: .w700)
                    .copyWith(height: 1.1),
              ),
              Text(labels.speedSymbol, style: style.text(color, size: 11)),
            ],
          ),
        ),
      ),
    );
  }
}
