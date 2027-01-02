import 'dart:math';

import 'package:meta/meta.dart';

const double _radians = pi / 180;
const double _earthRadius = 6371008.8;

/// A position on the earth in WGS 84 degrees.
///
/// {@category Routes}
@immutable
final class const GeoPoint({
  /// The latitude.
  required final double lat,

  /// The longitude.
  required final double lon,
}) {
  /// The distance to [other] in meters.
  double distanceTo(GeoPoint other) {
    final sinLat = sin((other.lat - lat) * _radians / 2);
    final sinLon = sin((other.lon - lon) * _radians / 2);
    final h =
        sinLat * sinLat +
        cos(lat * _radians) * cos(other.lat * _radians) * sinLon * sinLon;
    return 2 * _earthRadius * asin(min(1, sqrt(h)));
  }

  /// The direction to [other] in degrees, clockwise from north.
  double courseTo(GeoPoint other) {
    final (x, y) = offsetTo(other);
    return atan2(x, y) / _radians % 360;
  }

  /// How far [other] is to the east and to the north, in meters, on a flat
  /// map around this point. Only exact for points nearby.
  @internal
  (double, double) offsetTo(GeoPoint other) {
    // The short way, also across the 180th meridian.
    final lonDelta = (other.lon - lon + 540) % 360 - 180;
    return (
      lonDelta * cos(lat * _radians) * _radians * _earthRadius,
      (other.lat - lat) * _radians * _earthRadius,
    );
  }

  /// The point [meters] away in the direction [course], on a flat map around
  /// this point. Only exact for points nearby.
  @internal
  GeoPoint moved(double course, double meters) {
    final degrees = meters / _earthRadius / _radians;
    final east = degrees * sin(course * _radians) / cos(lat * _radians);
    return GeoPoint(
      lat: lat + degrees * cos(course * _radians),
      lon: (lon + east + 540) % 360 - 180,
    );
  }

  /// The point between this one and [other], where [t] goes from 0 to 1.
  GeoPoint lerp(GeoPoint other, double t) {
    final lonDelta = (other.lon - lon + 540) % 360 - 180;
    return GeoPoint(
      lat: lat + (other.lat - lat) * t,
      lon: (lon + lonDelta * t + 540) % 360 - 180,
    );
  }

  /// The distance to the line from [start] to [end] in meters, for lines that
  /// are not hundreds of kilometers away.
  @internal
  double distanceToSegment(GeoPoint start, GeoPoint end) {
    final (x, y) = offsetTo(start);
    final (endX, endY) = offsetTo(end);
    final (dx, dy) = (endX - x, endY - y);
    final square = dx * dx + dy * dy;
    final t = square == 0 ? 0.0 : (-(x * dx + y * dy) / square).clamp(0.0, 1.0);
    return sqrt(pow(x + dx * t, 2) + pow(y + dy * t, 2));
  }

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lon == lon;

  @override
  int get hashCode => Object.hash(lat, lon);

  @override
  String toString() => 'GeoPoint(lat: $lat, lon: $lon)';
}
