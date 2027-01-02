import 'package:meta/meta.dart';

/// A traffic light, a sign or a toll booth that the user has to watch, at a
/// place of the route.
///
/// {@category Traffic and speed limits}
@immutable
final class const TrafficControl({
  /// What it is.
  required final TrafficControlType type,

  /// How many meters it is from the start of the route.
  required final double distance,
}) {
  @override
  bool operator ==(Object other) =>
      other is TrafficControl &&
      other.type == type &&
      other.distance == distance;

  @override
  int get hashCode => Object.hash(type, distance);
}

/// What kind of [TrafficControl] it is.
///
/// {@category Traffic and speed limits}
enum TrafficControlType {
  /// A traffic light.
  trafficLight,

  /// A stop sign.
  stop,

  /// A sign to give way.
  giveWay,

  /// A railway crossing.
  railwayCrossing,

  /// A booth where the user stops to pay a toll.
  tollBooth,
}
