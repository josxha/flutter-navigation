import 'dart:async';

import 'package:navigation_engine/src/device_location.dart';
import 'package:navigation_engine/src/play_locations.dart';

/// The locations of a trip, to play it again, for example to look for an error.
///
/// ```dart
/// final recording = TripRecording();
/// controller.start(session, recording.record(locations));
/// ```
///
/// It has no routes. If the user got a new one during the trip, the controller
/// requests one again, and the answer can be different.
///
/// It has every place that the user was at, so ask before you send it.
///
/// {@category Simulation and recording}
final class TripRecording {
  /// Creates an empty recording.
  new() : _locations = [];

  /// Reads the JSON that [toJson] writes.
  new fromJson(Map<String, Object?> json)
    : _locations = [
        for (final location in json['locations']! as List<Object?>)
          .fromJson(location! as Map<String, Object?>),
      ];

  final List<DeviceLocation> _locations;

  /// The locations so far.
  List<DeviceLocation> get locations => List.unmodifiable(_locations);

  /// Adds the [locations] to the recording while something listens to the
  /// stream that this returns. It has the same locations.
  Stream<DeviceLocation> record(Stream<DeviceLocation> locations) =>
      locations.map((location) {
        _locations.add(location);
        return location;
      });

  /// The recording as JSON. Save the response of the routing service too, as
  /// the route is not in it.
  Map<String, Object?> toJson() => {
    'locations': [for (final location in _locations) location.toJson()],
  };

  /// Sends the locations again with the same time between them, or
  /// [speedFactor] times faster. Their times start now.
  Stream<DeviceLocation> play({double speedFactor = 1}) {
    if (!(speedFactor > 0)) {
      throw ArgumentError.value(speedFactor, 'speedFactor', 'must be positive');
    }
    if (_locations.isEmpty) return const Stream.empty();
    final now = DateTime.now();
    final start = _locations.first.time;
    return playLocations([
      for (final location in _locations)
        DeviceLocation(
          position: location.position,
          accuracy: location.accuracy,
          time: now.add(location.time.difference(start) * (1 / speedFactor)),
          course: location.course,
          speed: location.speed,
        ),
    ]);
  }
}
