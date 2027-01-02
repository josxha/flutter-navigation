import 'package:navigation_engine/src/geo.dart';

/// A location of the user, as the device reports it.
///
/// {@category Navigation}
final class const DeviceLocation({
  /// Where the user is.
  required final GeoPoint position,

  /// The radius in meters that the user is in.
  required final double accuracy,

  /// When the device measured the location.
  required final DateTime time,

  /// The direction of travel in degrees, clockwise from north. Null, `NaN` and
  /// negative values mean that it is unknown.
  final double? course,

  /// The speed in meters per second. Null, `NaN` and negative values mean that
  /// it is unknown.
  final double? speed,
}) {
  /// Reads the JSON that [toJson] writes.
  factory fromJson(Map<String, Object?> json) => DeviceLocation(
    position: GeoPoint(
      lat: (json['lat']! as num).toDouble(),
      lon: (json['lon']! as num).toDouble(),
    ),
    accuracy: (json['accuracy']! as num).toDouble(),
    time: .parse(json['time']! as String),
    course: (json['course'] as num?)?.toDouble(),
    speed: (json['speed'] as num?)?.toDouble(),
  );

  /// The location as JSON.
  Map<String, Object?> toJson() => {
    'lat': position.lat,
    'lon': position.lon,
    'accuracy': accuracy,
    'time': time.toUtc().toIso8601String(),
    'course': ?knownValue(course),
    'speed': ?knownValue(speed),
  };
}

/// The [value], or null if it means "unknown".
double? knownValue(double? value) =>
    value != null && value.isFinite && value >= 0 ? value : null;

/// Leaves out the values that mean "unknown".
extension KnownMotion on DeviceLocation {
  /// The [course], if the device knows it.
  double? get knownCourse => knownValue(course);

  /// The [speed], if the device knows it.
  double? get knownSpeed => knownValue(speed);
}
