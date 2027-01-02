# Testing

Try the navigation at your desk, without a GPS.

## Simulate a drive

```dart
SimulatedDrive(route, speedFactor: 3).play().listen(session.update);
```

The drive keeps to the speed limits of the route. With `followsSpeedLimits: false`, it has
the speeds that the routing service expects, which can be higher.

To test a new route, let the driver miss a turn:

```dart
SimulatedDrive(
  route,
  startDistance: state.distanceOnRoute,
  leavesRouteAt: state.distanceOnRoute + state.distanceToManeuver,
)
```

The drive goes straight on there, and ends after 300 meters. `leavingTurn` and
`leavingDistance` change that.

## Record a trip

A recording has the locations of a trip, for example to look for an error later:

```dart
final recording = TripRecording();
controller.start(session, recording.record(locations));

// Later, on the same route:
final recording = TripRecording.fromJson(json);
controller.start(NavigationSession(route), recording.play(speedFactor: 3));
```

A trip with a new route can't be played exactly, as the recording has no routes. The
controller requests a new one again then, and the answer can be different.

`recording.toJson()` is what to save, together with the response of the routing service.
It has every place that the user was at, so ask before you send it.
