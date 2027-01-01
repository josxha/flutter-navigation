import 'package:meta/meta.dart';

/// What the routing service says about a segment of the route, which is the
/// part between two points of its geometry.
///
/// The values are null if the service doesn't send them. Valhalla only does
/// with `filters` in the request.
final class const SegmentAnnotation(
  /// All values, also those that only your service has.
  final Map<String, Object?> json,
) {
  /// The speed limit, or null if it is unknown.
  SpeedLimit? get speedLimit => switch (json['maxspeed']) {
    {'none': true} => const NoSpeedLimit(),
    {'speed': final num speed, 'unit': final String unit} => switch (unit) {
      'km/h' => MaximumSpeed(speed.toDouble(), .kilometersPerHour),
      'mph' => MaximumSpeed(speed.toDouble(), .milesPerHour),
      'knots' => MaximumSpeed(speed.toDouble(), .knots),
      _ => null,
    },
    _ => null,
  };

  /// The expected speed in meters per second.
  double? get speed => (json['speed'] as num?)?.toDouble();

  /// The length in meters.
  double? get distance => (json['distance'] as num?)?.toDouble();

  /// The expected time in seconds.
  double? get duration => (json['duration'] as num?)?.toDouble();
}

/// How fast traffic may go.
sealed class const SpeedLimit();

/// There is no speed limit, as on parts of the German autobahn.
final class const NoSpeedLimit() extends SpeedLimit;

/// The highest allowed speed.
@immutable
final class const MaximumSpeed(
  /// The speed in [unit].
  final double value,

  /// The unit of [value].
  final SpeedUnit unit,
) extends SpeedLimit {
  /// The speed in another unit.
  double valueIn(SpeedUnit other) =>
      value * unit.metersPerSecond / other.metersPerSecond;

  @override
  bool operator ==(Object other) =>
      other is MaximumSpeed && other.value == value && other.unit == unit;

  @override
  int get hashCode => Object.hash(value, unit);

  @override
  String toString() => 'MaximumSpeed($value, ${unit.name})';
}

/// The unit of a speed.
enum SpeedUnit {
  /// Kilometers per hour.
  kilometersPerHour(1 / 3.6),

  /// Miles per hour.
  milesPerHour(0.44704),

  /// Nautical miles per hour.
  knots(1852 / 3600);

  const new(this.metersPerSecond);

  /// One of this unit in meters per second.
  final double metersPerSecond;
}
