import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/widgets/speed_limit_sign.dart';

/// The colors and text styles of the navigation widgets.
@immutable
class const NavigationStyle({
  /// The background of the instructions.
  final Color bannerColor = const Color(0xFF0B5D3B),

  /// The text and icons on [bannerColor].
  final Color onBannerColor = const Color(0xFFFFFFFF),

  /// The background of the trip progress and of the buttons.
  final Color surfaceColor = const Color(0xFFFFFFFF),

  /// The text and icons on [surfaceColor].
  final Color onSurfaceColor = const Color(0xFF1B1F23),

  /// The line of the route.
  final Color routeColor = const Color(0xFF2F7DF6),

  /// The border of the route.
  final Color routeBorderColor = const Color(0xFF1A4FB0),

  /// The part of the route that the user has done.
  final Color traveledColor = const Color(0xFF9AA5B1),

  /// The sign for the speed limit, or null to show none.
  final SpeedLimitDesign? speedLimitDesign = .vienna,

  /// The base of all text. The widgets set the size and the weight.
  final TextStyle textStyle = const TextStyle(),
}) {
  /// A style for dark maps.
  static const dark = NavigationStyle(
    bannerColor: Color(0xFF0E4A31),
    surfaceColor: Color(0xFF1E2329),
    onSurfaceColor: Color(0xFFF1F3F5),
    traveledColor: Color(0xFF5B6570),
  );

  /// The text style on [color].
  TextStyle text(
    Color color, {
    required double size,
    FontWeight weight = .w400,
  }) => textStyle.copyWith(
    color: color,
    fontSize: size,
    fontWeight: weight,
    decoration: TextDecoration.none,
  );
}
