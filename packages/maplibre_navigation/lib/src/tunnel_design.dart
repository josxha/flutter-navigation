import 'package:flutter/foundation.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/navigation_view.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// How a [NavigationView] looks while the user is in a tunnel, such as dark.
///
/// It needs the [NavigationRoute.sections] of the routing service.
///
/// {@category Map}
@immutable
class const TunnelDesign({
  /// The colors and text styles.
  final NavigationStyle style = NavigationStyle.dark,

  /// The style of the map, or null to keep it. A device can be without a
  /// connection in a tunnel, and the map stays empty if it can't load the
  /// style and its tiles.
  final MapStyle? mapStyle,

  /// The length in meters from which on a tunnel counts, so that the colors
  /// don't change for a moment in each underpass.
  final double minLength = 300,
});
