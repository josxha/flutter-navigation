import 'dart:math';

import 'package:meta/meta.dart';
import 'package:navigation_engine/src/route.dart';

/// A part of a route on a special kind of road, such as in a tunnel.
///
/// {@category Routes}
@immutable
final class const RouteSection({
  /// What is special there.
  required final RouteSectionType type,

  /// Where it starts, in meters from the start of the route.
  required final double distance,

  /// Where it ends, in meters from the start of the route.
  required final double endDistance,

  /// The name of a tunnel, if the service knows it.
  final String? name,
}) {
  @override
  bool operator ==(Object other) =>
      other is RouteSection &&
      other.type == type &&
      other.distance == distance &&
      other.endDistance == endDistance &&
      other.name == name;

  @override
  int get hashCode => Object.hash(type, distance, endDistance, name);
}

/// What is special about a [RouteSection].
///
/// {@category Routes}
enum RouteSectionType {
  /// A motorway.
  motorway('motorway'),

  /// A road that costs money.
  toll('toll'),

  /// A tunnel, where the GPS usually doesn't work.
  tunnel('tunnel'),

  /// A ferry.
  ferry('ferry'),

  /// A road that not everybody may use, such as one that is only for
  /// residents.
  restricted('restricted');

  const new(this.osrmName);

  /// The name in the OSRM format.
  final String osrmName;
}

/// Where a route enters a country.
///
/// {@category Routes}
@immutable
final class const RouteCountry({
  /// The code of the country in ISO 3166-1 alpha-2, such as `US`.
  required final String code,

  /// Where the country starts, in meters from the start of the route.
  required final double distance,
}) {
  @override
  bool operator ==(Object other) =>
      other is RouteCountry && other.code == code && other.distance == distance;

  @override
  int get hashCode => Object.hash(code, distance);
}

/// What is known about a place of a route.
///
/// {@category Routes}
extension RoutePlaces on NavigationRoute {
  /// The section of this [type] that is [distance] meters from the start, or
  /// null if there is none.
  RouteSection? sectionAt(double distance, RouteSectionType type) => sections
      .where(
        (section) =>
            section.type == type &&
            section.distance <= distance &&
            distance < section.endDistance,
      )
      .firstOrNull;

  /// Where the road of this [type] around [distance] starts and ends. It can
  /// have several sections in a row, such as tunnels with different names.
  ///
  /// Null if there is none.
  ({double start, double end})? stretchAt(
    double distance,
    RouteSectionType type,
  ) {
    final section = sectionAt(distance, type);
    if (section == null) return null;
    var (start, end) = (section.distance, section.endDistance);
    bool isNext(RouteSection other) =>
        other.type == type &&
        other.distance <= end &&
        other.endDistance >= start &&
        (other.distance < start || other.endDistance > end);
    while (sections.any(isNext)) {
      final next = sections.firstWhere(isNext);
      start = min(start, next.distance);
      end = max(end, next.endDistance);
    }
    return (start: start, end: end);
  }

  /// The code of the country that is [distance] meters from the start, such as
  /// `US`. Null if the routing service doesn't tell.
  String? countryAt(double distance) => countries
      .where((country) => country.distance <= distance)
      .lastOrNull
      ?.code;
}
