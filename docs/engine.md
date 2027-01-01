# Engine

`NavigationSession` follows the user along a route. It needs a route, and the
locations of the device. [NavigationController](widgets.md#controller) runs one for
your widgets, so use a session directly only for something of your own.

## Get a route

Request it from a routing service with a response in the OSRM format, such as
Valhalla, OSRM, Mapbox or GraphHopper:

```dart
final route = NavigationRoute.parseOsrm(response).first;
```

The geometry needs 6 decimals: request it with `geometries=polyline6`, or with
`"shape_format": "polyline6"` from Valhalla. For a service that only sends 5, pass
`polylinePrecision: 5`. With the wrong number, the route is in another place.

Ask the service for the steps, and for banner and voice instructions. OSRM itself
sends neither, so the engine writes the banners for it from the maneuvers and the
names of the roads. There is no voice then.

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

## Without GPS

Call `estimate` about once per second while there is no location, for example in a
tunnel:

```dart
final state = session.estimate(DateTime.now());
```

The position moves on with the last speed for up to 2 minutes, and
`state.isEstimated` is true.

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
