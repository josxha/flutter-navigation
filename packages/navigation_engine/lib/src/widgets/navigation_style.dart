import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/widgets/speed_limit_sign.dart';

/// The colors and text styles of the navigation widgets.
///
/// {@category Widgets}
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

  /// The parts of the route with [Congestion.moderate].
  final Color moderateTrafficColor = const Color(0xFFF5A623),

  /// The parts of the route with [Congestion.heavy].
  final Color heavyTrafficColor = const Color(0xFFE5532D),

  /// The parts of the route with [Congestion.severe].
  final Color severeTrafficColor = const Color(0xFF9B1C1C),

  /// The lines of the other routes.
  final Color alternativeColor = const Color(0xFF8FA9C9),

  /// The name of the road, on [routeColor].
  final Color onRouteColor = const Color(0xFFFFFFFF),

  /// The border of the route.
  final Color routeBorderColor = const Color(0xFF1A4FB0),

  /// The part of the route that the user has done.
  final Color traveledColor = const Color(0xFF9AA5B1),

  /// The arrow on the route at the next maneuver, with a border in
  /// [routeBorderColor].
  final Color turnArrowColor = const Color(0xFFFFFFFF),

  /// The button that ends the navigation.
  final Color endColor = const Color(0xFFC62828),

  /// The icon on [endColor].
  final Color onEndColor = const Color(0xFFFFFFFF),

  /// The background of the traffic jam or the incident ahead.
  final Color alertColor = const Color(0xFFFFC94D),

  /// The text on [alertColor].
  final Color onAlertColor = const Color(0xFF1B1F23),

  /// The speed of the user above the speed limit.
  final Color speedingColor = const Color(0xFFC62828),

  /// The sign for the speed limit. Without it, the one of the country that the
  /// user is in, if the routing service tells it.
  final SpeedLimitDesign? speedLimitDesign,

  /// The base of all text. The widgets set the size and the weight.
  final TextStyle textStyle = const TextStyle(),
}) {
  /// A style for dark maps.
  static const dark = NavigationStyle(
    bannerColor: Color(0xFF0E4A31),
    surfaceColor: Color(0xFF1E2329),
    onSurfaceColor: Color(0xFFF1F3F5),
    traveledColor: Color(0xFF5B6570),
    speedingColor: Color(0xFFFF8A80),
  );

  /// A copy with other values.
  NavigationStyle copyWith({
    Color? bannerColor,
    Color? onBannerColor,
    Color? surfaceColor,
    Color? onSurfaceColor,
    Color? routeColor,
    Color? moderateTrafficColor,
    Color? heavyTrafficColor,
    Color? severeTrafficColor,
    Color? alternativeColor,
    Color? onRouteColor,
    Color? routeBorderColor,
    Color? traveledColor,
    Color? turnArrowColor,
    Color? endColor,
    Color? onEndColor,
    Color? alertColor,
    Color? onAlertColor,
    Color? speedingColor,
    SpeedLimitDesign? speedLimitDesign,
    TextStyle? textStyle,
  }) => NavigationStyle(
    bannerColor: bannerColor ?? this.bannerColor,
    onBannerColor: onBannerColor ?? this.onBannerColor,
    surfaceColor: surfaceColor ?? this.surfaceColor,
    onSurfaceColor: onSurfaceColor ?? this.onSurfaceColor,
    routeColor: routeColor ?? this.routeColor,
    moderateTrafficColor: moderateTrafficColor ?? this.moderateTrafficColor,
    heavyTrafficColor: heavyTrafficColor ?? this.heavyTrafficColor,
    severeTrafficColor: severeTrafficColor ?? this.severeTrafficColor,
    alternativeColor: alternativeColor ?? this.alternativeColor,
    onRouteColor: onRouteColor ?? this.onRouteColor,
    routeBorderColor: routeBorderColor ?? this.routeBorderColor,
    traveledColor: traveledColor ?? this.traveledColor,
    turnArrowColor: turnArrowColor ?? this.turnArrowColor,
    endColor: endColor ?? this.endColor,
    onEndColor: onEndColor ?? this.onEndColor,
    alertColor: alertColor ?? this.alertColor,
    onAlertColor: onAlertColor ?? this.onAlertColor,
    speedingColor: speedingColor ?? this.speedingColor,
    speedLimitDesign: speedLimitDesign ?? this.speedLimitDesign,
    textStyle: textStyle ?? this.textStyle,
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
