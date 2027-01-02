import 'dart:math';

/// The elevations along a route, in meters above the sea.
///
/// {@category Elevations}
final class ElevationProfile {
  /// Creates a profile of [elevations] with the same distance between them,
  /// from the start to the end of a route of [distance] meters.
  ///
  /// Throws an [ArgumentError] with fewer than two elevations.
  new({required this.distance, required this.elevations}) {
    if (elevations.length < 2) {
      throw ArgumentError.value(elevations, 'elevations', 'needs two values');
    }
  }

  /// The length of the route in meters.
  final double distance;

  /// The elevations from the start to the end.
  final List<double> elevations;

  /// The lowest elevation.
  late final double lowest = elevations.reduce(min);

  /// The highest elevation.
  late final double highest = elevations.reduce(max);

  /// How many meters the route goes up.
  double get ascent => changeFrom(0).ascent;

  /// How many meters the route goes down.
  double get descent => changeFrom(0).descent;

  /// The elevation [distance] meters from the start.
  double elevationAt(double distance) {
    final at = _indexAt(distance);
    final i = min(at.floor(), elevations.length - 2);
    return elevations[i] + (elevations[i + 1] - elevations[i]) * (at - i);
  }

  double _indexAt(double distance) => this.distance <= 0
      ? 0
      : (distance / this.distance).clamp(0, 1) * (elevations.length - 1);

  /// How many meters the rest of the route goes up and down, [distance] meters
  /// from the start.
  ///
  /// A climb or a descent below 10 meters doesn't count, as the data is not
  /// that exact. They would add up on a flat road, or on a road along a slope.
  /// So the values of a road with many curves are still too high.
  ({double ascent, double descent}) changeFrom(double distance) {
    const smallest = 10.0;
    var (ascent, descent) = (0.0, 0.0);
    final start = elevationAt(distance);
    // Where the current climb or descent started, and the range since then.
    var last = start;
    var (low, high) = (start, start);
    var isUp = false;
    var isDown = false;
    for (var i = _indexAt(distance).floor() + 1; i < elevations.length; i++) {
      final next = elevations[i];
      if (!isDown && high - next >= smallest) {
        // The highest place, which is the end of a climb if there was one.
        if (isUp) ascent += high - last;
        (last, low, isUp, isDown) = (high, next, false, true);
      } else if (!isUp && next - low >= smallest) {
        // The lowest place, which is the end of a descent if there was one.
        if (isDown) descent += last - low;
        (last, high, isUp, isDown) = (low, next, true, false);
      }
      low = min(low, next);
      high = max(high, next);
    }
    if (isUp) ascent += high - last;
    if (isDown) descent += last - low;
    return (ascent: ascent, descent: descent);
  }
}
