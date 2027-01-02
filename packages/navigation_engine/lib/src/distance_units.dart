import 'package:navigation_engine/src/segment_annotation.dart';

/// The units of distances and speeds.
///
/// {@category Languages and units}
enum DistanceUnits {
  /// Meters, kilometers and km/h.
  metric('m', 1, 'km', 1000, .kilometersPerHour),

  /// Feet, miles and mph, as in the United States.
  imperial('ft', 0.3048, 'mi', 1609.344, .milesPerHour),

  /// Yards, miles and mph, as in the United Kingdom.
  imperialYards('yd', 0.9144, 'mi', 1609.344, .milesPerHour),

  /// Meters, nautical miles and knots, as on the water.
  nautical('m', 1, 'nmi', 1852, .knots);

  const new(
    this.smallSymbol,
    this.metersPerSmall,
    this.largeSymbol,
    this.metersPerLarge,
    this.speed,
  );

  /// The symbol of the unit for short distances.
  final String smallSymbol;

  /// One of the unit for short distances in meters.
  final double metersPerSmall;

  /// The symbol of the unit for long distances.
  final String largeSymbol;

  /// One of the unit for long distances in meters.
  final double metersPerLarge;

  /// The unit of speeds.
  final SpeedUnit speed;

  /// Whether to ask a routing service for the imperial units instead of the
  /// metric ones, as most know no others.
  bool get isImperial => this == imperial || this == imperialYards;
}
