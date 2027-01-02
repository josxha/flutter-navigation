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
  /// The same data with another [speedLimit] or [congestion], for example from
  /// another service. Start with `SegmentAnnotation({})` if there is none.
  SegmentAnnotation copyWith({
    SpeedLimit? speedLimit,
    Congestion? congestion,
  }) => SegmentAnnotation({
    ...json,
    'maxspeed': ?switch (speedLimit) {
      null => null,
      NoSpeedLimit() => const {'none': true},
      MaximumSpeed(:final value, unit: .kilometersPerHour) => {
        'speed': value,
        'unit': 'km/h',
      },
      MaximumSpeed(:final value, unit: .milesPerHour) => {
        'speed': value,
        'unit': 'mph',
      },
      MaximumSpeed(:final value, unit: .knots) => {
        'speed': value,
        'unit': 'knots',
      },
      MaximumSpeed(:final metersPerSecond) => {
        'speed': metersPerSecond * 3.6,
        'unit': 'km/h',
      },
    },
    'congestion': ?congestion?.name,
  });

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

  /// How much traffic there is, or null if it is unknown.
  Congestion? get congestion => _congestions[json['congestion']];

  static final Map<String, Congestion> _congestions = Congestion.values
      .asNameMap();

  /// The expected speed in meters per second.
  double? get speed => (json['speed'] as num?)?.toDouble();

  /// The length in meters.
  double? get distance => (json['distance'] as num?)?.toDouble();

  /// The expected time in seconds.
  double? get duration => (json['duration'] as num?)?.toDouble();
}

/// How much traffic there is on a road.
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
