import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';

/// The design of a [SpeedLimitSign].
///
/// {@category Widgets}
enum SpeedLimitDesign {
  /// Round with a red border, as in most countries.
  vienna,

  /// A white rectangle, as in the United States.
  unitedStates,

  /// A white rectangle with another text, as in Canada.
  canada;

  /// The design of the country with this [code] in ISO 3166-1 alpha-2, such as
  /// `US`. Without a [code], it is [vienna].
  static SpeedLimitDesign forCountry(String? code) => switch (code) {
    'US' || 'AS' || 'GU' || 'MP' || 'PR' || 'VI' => unitedStates,
    'CA' => canada,
    _ => vienna,
  };
}

/// A traffic sign with the speed limit of a road.
///
/// {@category Widgets}
class const SpeedLimitSign({
  /// The speed limit to show.
  required final MaximumSpeed speedLimit,

  super.key,

  /// The colors and text styles, with the
  /// [NavigationStyle.speedLimitDesign]. Without one, it is
  /// [SpeedLimitDesign.vienna].
  final NavigationStyle style = const NavigationStyle(),

  /// The texts, and the units of the speed.
  final NavigationLabels labels = const NavigationLabels(),
}) extends StatelessWidget {
  /// The height of the largest design.
  static const maxHeight = 68.0;

  static const _black = Color(0xFF000000);
  static const _white = Color(0xFFFFFFFF);
  static const _shadow = [BoxShadow(color: Color(0x33000000), blurRadius: 6)];

  @override
  Widget build(BuildContext context) {
    final speed = '${labels.speed(speedLimit.metersPerSecond)}';
    return Semantics(
      container: true,
      label: '${labels.speedLimit} $speed ${labels.speedSymbol}',
      excludeSemantics: true,
      // A sign has one size, so its text doesn't scale.
      child: MediaQuery.withNoTextScaling(
        child: switch (style.speedLimitDesign ?? .vienna) {
          // The signs have these texts in every language.
          .unitedStates => _buildRectangle('SPEED\nLIMIT', speed),
          .canada => _buildRectangle('MAXIMUM', speed),
          .vienna => _buildVienna(speed),
        },
      ),
    );
  }

  Widget _buildVienna(String speed) => Container(
    width: 56,
    height: 56,
    alignment: .center,
    decoration: BoxDecoration(
      color: _white,
      shape: .circle,
      border: .all(color: const Color(0xFFD0021B), width: 6),
      boxShadow: _shadow,
    ),
    child: Text(speed, style: _text(speed.length > 2 ? 19 : 24, .w800)),
  );

  Widget _buildRectangle(String title, String speed) => Container(
    width: 52,
    height: maxHeight,
    padding: const .symmetric(vertical: 4),
    decoration: BoxDecoration(
      color: _white,
      borderRadius: .circular(6),
      border: .all(width: 2),
      boxShadow: _shadow,
    ),
    child: Column(
      mainAxisAlignment: .spaceEvenly,
      children: [
        FittedBox(
          fit: .scaleDown,
          child: Text(
            title,
            textAlign: .center,
            style: _text(9, .w700).copyWith(height: 1.1),
          ),
        ),
        Text(speed, style: _text(24, .w800).copyWith(height: 1)),
      ],
    ),
  );

  TextStyle _text(double size, FontWeight weight) =>
      style.text(_black, size: size, weight: weight);
}
