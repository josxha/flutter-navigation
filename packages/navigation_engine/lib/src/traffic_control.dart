/// A traffic light or a sign that the user has to watch, at a place of the
/// route.
final class const TrafficControl({
  /// What it is.
  required final TrafficControlType type,

  /// How many meters it is from the start of the route.
  required final double distance,
});

/// What kind of [TrafficControl] it is.
enum TrafficControlType {
  /// A traffic light.
  trafficLight('traffic_signal'),

  /// A stop sign.
  stop('stop_sign'),

  /// A sign to give way.
  giveWay('yield_sign'),

  /// A railway crossing.
  railwayCrossing('railway_crossing');

  const new(this.osrmName);

  /// The name in the OSRM format, which only Mapbox sends.
  final String osrmName;
}
