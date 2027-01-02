# Engine

`NavigationSession` follows the user along a route. It needs a
[route](routing.md), and the locations of the device. [NavigationController](widgets.md#controller) runs one for
your widgets, so use a session directly only for something of your own.

## Follow the user

Create a session, and give it each location:

```dart
final session = NavigationSession(route);

final state = session.update(
  DeviceLocation(
    position: GeoPoint(lat: 47.8, lon: 13.04),
    accuracy: 5,
    time: DateTime.now(),
    course: 90,
    speed: 12,
  ),
);
```

The state has everything to show:

| Property                                     | Content                                    |
|----------------------------------------------|--------------------------------------------|
| `status`                                     | On the route, off the route, or arrived    |
| `position`, `course`                         | Where to show the user, and the direction  |
| `visualInstruction`, `spokenInstruction`     | What to show and say now                   |
| `distanceToManeuver`, `durationToManeuver`   | What is left until the next maneuver       |
| `distanceRemaining`, `durationRemaining`     | What is left until the destination         |
| `annotation`                                 | Data about the road, such as the speed limit |

`spokenInstruction` is the same object until the next one. Say it only if it is not
`identical` to the one before.

## Leave the route

With the status `offRoute`, request a new route from `state.position` to
`state.remainingWaypoints`. Then follow it:

```dart
session.changeRoute(newRoute);
```

By default, the user is off the route from 50 m. Pass an `OffRouteRule` with other
values, or extend it for a rule of your own.

`state.isWrongWay` is true if the user goes back along the route, which counts as off the
route after 50 m. `OffRouteRule(maxWrongWay: null)` turns that off.

## Without GPS

Call `estimate` about once per second while there is no location, for example in a
tunnel:

```dart
final state = session.estimate(DateTime.now());
```

`state.isEstimated` is true then. `estimation` decides what happens with the position:

| `NavigationSession(route, estimation: …)` | Without a location                         |
|-------------------------------------------|--------------------------------------------|
| `.lastSpeed()`, the default               | goes on with the last speed of the user    |
| `.routeSpeed()`                           | goes on with the expected speed of the road |
| `.none()`                                 | stays at the last location                 |

The first two stop after 2 minutes, which `maxDuration` changes.

## Resume a trip

Save the response of the routing service once, and `session.toJson()` after each
location. After a restart of the app, continue with both:

```dart
final session = NavigationSession(route, savedTrip: savedTrip);
```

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
