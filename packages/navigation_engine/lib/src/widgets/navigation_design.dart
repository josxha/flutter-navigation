import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/navigation_controller.dart';
import 'package:navigation_engine/src/trip_state.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';
import 'package:navigation_engine/src/widgets/navigation_overlay.dart';
import 'package:navigation_engine/src/widgets/navigation_style.dart';
import 'package:navigation_engine/src/widgets/part_design.dart';

/// Which widgets a [NavigationOverlay] has in its places.
///
/// A hidden part stays hidden, also with a widget of your own. The [speeds] and
/// the [buttons] are hidden if all of their parts are.
///
/// {@category Widgets}
@immutable
class const NavigationDesign({
  /// The next maneuver, at the top.
  final PartDesign<NavigationData> instructions = const .standard(),

  /// The time and distance left, at the bottom.
  final PartDesign<NavigationData> tripProgress = const .standard(),

  /// The speed limit and the speed of the user, at the left.
  final PartDesign<NavigationData> speeds = const .standard(),

  /// The buttons for the voice and the camera, at the right.
  final PartDesign<NavigationData> buttons = const .standard(),

  /// The name of the road, or an alert or a note about the GPS in its place.
  final PartDesign<NavigationData> roadName = const .standard(),
});

/// What a widget of your own in a [NavigationDesign] can show and do.
///
/// {@category Widgets}
@immutable
class const NavigationData({
  /// The trip.
  required final NavigationController controller,

  /// Whether the camera of the map follows the user.
  required final bool isFollowing,

  /// Lets the camera follow with true, and shows the whole route with false.
  /// Null if the map can't do that.
  required final ValueChanged<bool>? onFollowingChanged,

  /// Zooms by 1 or -1 levels. Null if the map can't do that.
  required final ValueChanged<double>? onZoom,

  /// Ends the navigation. Null if the app has no callback for that.
  required final VoidCallback? onEnd,

  /// The colors and text styles of the other parts.
  required final NavigationStyle style,

  /// The texts, and the format of distances and times.
  required final NavigationLabels labels,
}) {
  /// The state of the trip, or null before the first location and without a
  /// route.
  TripState? get state => controller.state;
}
