import 'dart:math';

import 'package:navigation_engine/src/geo.dart';
import 'package:navigation_engine/src/route.dart';

/// Finds the parts of [route] that go along lines from other maps.
///
/// Create it once for a route and use it for many lines, as it sorts the
/// segments of the route by their place first.
class RoutePartFinder {
  /// Creates the finder.
  new(this.route) {
    for (var i = 0; i + 1 < route.geometry.length; i++) {
      final (from, to) = (route.geometry[i], route.geometry[i + 1]);
      const marginLat = _maxDistance / 111195;
      final marginLon = marginLat / cos(from.lat * pi / 180);
      final (minLat, maxLat) = (min(from.lat, to.lat), max(from.lat, to.lat));
      final (minLon, maxLon) = (min(from.lon, to.lon), max(from.lon, to.lon));
      for (
        var y = _cell(minLat - marginLat);
        y <= _cell(maxLat + marginLat);
        y++
      ) {
        for (
          var x = _cell(minLon - marginLon);
          x <= _cell(maxLon + marginLon);
          x++
        ) {
          (_segments[(y, x)] ??= []).add(i);
        }
      }
    }
  }

  /// The route to look at.
  final NavigationRoute route;

  /// The segments of the route in each square of 0.01 degrees.
  final _segments = <(int, int), List<int>>{};

  static int _cell(double degrees) => (degrees * 100).floor();

  // The other direction of a wide road is about 20 m away, but a line can also
  // be as wrong.
  static const _maxDistance = 30.0;

  /// How far apart the places are that are compared.
  static const _step = 100.0;

  /// How long the line can be somewhere else, for example on the other lanes of
  /// a road that splits.
  static const _maxGap = 300.0;

  /// Returns the longest part of [route] that goes along [line] in the same
  /// direction, in meters from the start of the route. Null if there is none.
  ///
  /// The line can be some meters beside the route, which can also join it or
  /// leave it on the way. A line with a single place has no direction.
  ({double start, double end})? find(List<GeoPoint> line) {
    if (line.isEmpty) return null;
    final length = lengthOf(line);
    if (length < 1) {
      // Without a direction, it has to be closer.
      final place = _match(line.first, maxDistance: 10);
      return place == null ? null : (start: place, end: place);
    }

    ({double start, double end})? longest;
    double? start;
    var end = 0.0;
    var lastMatch = 0.0;
    void finish() {
      if (start case final from?) {
        if (longest == null || end - from > longest!.end - longest!.start) {
          longest = (start: from, end: end);
        }
      }
      start = null;
    }

    final step = min(_step, length / 4);
    var next = 0.0;
    var done = 0.0;
    for (var i = 0; i + 1 < line.length; i++) {
      final (from, to) = (line[i], line[i + 1]);
      final part = from.distanceTo(to);
      if (part == 0) continue;
      final isLast = i + 2 == line.length;
      while (next <= done + part || (isLast && next < length + step)) {
        final at = min(next, done + part);
        next += step;
        if (start != null && at - lastMatch > _maxGap) finish();
        final place = _match(
          from.lerp(to, (at - done) / part),
          direction: from.offsetTo(to),
          from: start == null ? 0 : end - 20,
          // Not to a part of the route that comes back later.
          to: start == null
              ? double.infinity
              : end + 2 * (at - lastMatch) + _step,
        );
        if (place == null) continue;
        start ??= place;
        end = max(end, place);
        if (start == place) end = place;
        lastMatch = at;
      }
      done += part;
    }
    finish();
    final found = longest;
    // A route that only crosses the line, or leaves the road before it.
    if (found == null || found.end - found.start < min(_step, length / 2)) {
      return null;
    }
    return found;
  }

  /// The place on the route that is next to [position], and goes in
  /// [direction].
  double? _match(
    GeoPoint position, {
    (double, double)? direction,
    double maxDistance = _maxDistance,
    double from = 0,
    double to = double.infinity,
  }) {
    final cell = (_cell(position.lat), _cell(position.lon));
    double? best;
    var bestDistance = maxDistance;
    for (final i in _segments[cell] ?? const <int>[]) {
      final (x, y) = position.offsetTo(route.geometry[i]);
      final (endX, endY) = position.offsetTo(route.geometry[i + 1]);
      final (dx, dy) = (endX - x, endY - y);
      final length = sqrt(dx * dx + dy * dy);
      if (length == 0) continue;
      if (direction case (final east, final north)) {
        // More than 60 degrees to the side.
        final size = sqrt(east * east + north * north);
        if (dx * east + dy * north < 0.5 * length * size) continue;
      }
      final t = (-(x * dx + y * dy) / (length * length)).clamp(0.0, 1.0);
      final distance = sqrt(pow(x + dx * t, 2) + pow(y + dy * t, 2));
      if (distance > bestDistance) continue;
      final start = route.distanceAt(i);
      final place = start + (route.distanceAt(i + 1) - start) * t;
      if (place < from || place > to) continue;
      // The first one if the route comes back.
      if (best != null && distance == bestDistance) continue;
      best = place;
      bestDistance = distance;
    }
    return best;
  }

  /// The length of [line] in meters.
  static double lengthOf(List<GeoPoint> line) {
    var length = 0.0;
    for (var i = 0; i + 1 < line.length; i++) {
      length += line[i].distanceTo(line[i + 1]);
    }
    return length;
  }
}
