import 'package:meta/meta.dart';

/// What is known about a segment of the route, which is the part between two
/// points of its geometry.
///
/// The values can come from the routing service or from any other source, and
/// are null if they are unknown. Valhalla only sends them with `filters` in the
/// request.
///
/// {@category Traffic and speed limits}
final class const SegmentAnnotation({
  /// The speed limit.
  final SpeedLimit? speedLimit,

  /// How much traffic there is.
  final Congestion? congestion,

  /// The expected speed in meters per second.
  final double? speed,

  /// The length in meters.
  final double? distance,

  /// The expected time in seconds.
  final double? duration,

  /// Further values that only your source has, by their names there.
  final Map<String, Object?> extras = const {},
}) {
  /// The same data with other values, for example from another source. Those
  /// that are null stay as they are.
  SegmentAnnotation copyWith({
    SpeedLimit? speedLimit,
    Congestion? congestion,
    double? speed,
    double? distance,
    double? duration,
    Map<String, Object?>? extras,
  }) => SegmentAnnotation(
    speedLimit: speedLimit ?? this.speedLimit,
    congestion: congestion ?? this.congestion,
    speed: speed ?? this.speed,
    distance: distance ?? this.distance,
    duration: duration ?? this.duration,
    extras: extras ?? this.extras,
  );
}

/// How much traffic there is on a road.
///
/// {@category Traffic and speed limits}
enum Congestion {
  /// No delay.
  low,

  /// A small delay.
  moderate,

  /// A large delay.
  heavy,

  /// Hardly moving.
  severe,
}

/// How fast traffic may go.
///
/// {@category Traffic and speed limits}
sealed class const SpeedLimit();

/// There is no speed limit, as on parts of the German autobahn.
///
/// {@category Traffic and speed limits}
final class const NoSpeedLimit() extends SpeedLimit;

/// The highest allowed speed.
///
/// {@category Traffic and speed limits}
@immutable
final class const MaximumSpeed(
  /// The speed in [unit].
  final double value,

  /// The unit of [value].
  final SpeedUnit unit,
) extends SpeedLimit {
  /// The speed in meters per second.
  double get metersPerSecond => value * unit.inMetersPerSecond;

  @override
  bool operator ==(Object other) =>
      other is MaximumSpeed && other.value == value && other.unit == unit;

  @override
  int get hashCode => Object.hash(value, unit);

  @override
  String toString() => 'MaximumSpeed($value, ${unit.name})';
}

/// The unit of a speed.
///
/// {@category Traffic and speed limits}
enum SpeedUnit {
  /// Kilometers per hour.
  kilometersPerHour('km/h', 1 / 3.6),

  /// Miles per hour.
  milesPerHour('mph', 0.44704),

  /// Nautical miles per hour.
  knots('kn', 1852 / 3600),

  /// Meters per second.
  metersPerSecond('m/s', 1);

  const new(this.symbol, this.inMetersPerSecond);

  /// The symbol, such as `km/h`.
  final String symbol;

  /// One of this unit in meters per second.
  final double inMetersPerSecond;
}
