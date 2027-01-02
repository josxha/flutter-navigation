/// Something that disturbs the traffic, such as an accident.
///
/// {@category Traffic and speed limits}
final class const Incident({
  /// Identifies the incident.
  required final String id,

  /// What happened, or null for a type that this package doesn't know.
  required final IncidentType? type,

  /// The index of the point of the route where the incident starts.
  required final int startIndex,

  /// The index of the point of the route where the incident ends.
  final int? endIndex,

  /// A short description.
  final String? description,

  /// A longer description.
  final String? longDescription,

  /// When the incident started or will start.
  final DateTime? startsAt,

  /// When the incident ended or will end.
  final DateTime? endsAt,

  /// How much the incident affects the traffic.
  final IncidentImpact? impact,

  /// Whether the road is closed.
  final bool isClosed = false,

  /// The names of the roads.
  final List<String> roadNames = const [],
}) {
  /// The same incident at other points of a route.
  Incident copyWith({required int startIndex, required int? endIndex}) =>
      Incident(
        id: id,
        type: type,
        startIndex: startIndex,
        endIndex: endIndex,
        description: description,
        longDescription: longDescription,
        startsAt: startsAt,
        endsAt: endsAt,
        impact: impact,
        isClosed: isClosed,
        roadNames: roadNames,
      );
}

/// What kind of [Incident] it is.
///
/// {@category Traffic and speed limits}
enum IncidentType {
  /// An accident.
  accident('accident'),

  /// A traffic jam.
  congestion('congestion'),

  /// Road works.
  construction('construction'),

  /// A broken-down vehicle.
  disabledVehicle('disabled_vehicle'),

  /// Some lanes can't be used.
  laneRestriction('lane_restriction'),

  /// A disturbance of public transport.
  massTransit('mass_transit'),

  /// Anything else.
  miscellaneous('miscellaneous'),

  /// Other news.
  otherNews('other_news'),

  /// An event, such as a concert.
  plannedEvent('planned_event'),

  /// A closed road.
  roadClosure('road_closure'),

  /// Something dangerous on the road.
  roadHazard('road_hazard'),

  /// Bad weather.
  weather('weather');

  const new(this.osrmName);

  /// The name in the OSRM format.
  final String osrmName;
}

/// How much an [Incident] affects the traffic.
///
/// {@category Traffic and speed limits}
enum IncidentImpact {
  /// The service doesn't know.
  unknown,

  /// As bad as it gets.
  critical,

  /// A lot.
  major,

  /// A little.
  minor,

  /// Hardly.
  low,
}
