import 'dart:math';

/// The zoom of the camera while it follows the user, so that the next maneuver
/// in [distance] meters comes into view.
///
/// It is [zoom] near the maneuver, and never less than [minZoom].
double followingZoom(
  double distance, {
  required double zoom,
  required double minZoom,
}) {
  // A phone shows about that much of the road ahead at the zoom 17.
  final visible = 150 * pow(2, 17 - zoom);
  final levels = log(max(1, distance / visible)) / ln2;
  return max(min(minZoom, zoom), zoom - levels);
}
