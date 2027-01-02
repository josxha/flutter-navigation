# Traffic lights and elevations

What is along the road, for a route of any service.

## Traffic lights and signs

The map shows the traffic lights, stop signs, signs to give way and railway crossings
ahead of the user. A Valhalla server has the traffic lights for a route of any
service:

```dart
final trafficControls = ValhallaTrafficControlService(
  url: Uri.parse('https://example.com/trace_attributes'),
  costing: 'auto',
);

NavigationController(
  requestRoute: routing.reroute,
  requestTrafficControls: trafficControls.requestTrafficControls,
)
```

The controller calls the function for each new route, which is one more request, or
several for a route over 190 km. Valhalla allows no more at once. You
can also pass your own, see [other sources](own-data.md).

`controller.trafficControls` has those ahead, with the next one first.

## Elevations

`ValhallaElevationService` requests the elevations of any route, also of one from
another service. Extend `ElevationService` for another provider.

```dart
final elevations = ValhallaElevationService(
  url: Uri.parse('https://example.com/height'),
);

final profile = await elevations.requestProfile(route);
```

`ElevationChart` shows the profile, with the climbs that are left:

![The elevations of a route](../images/elevation-chart.webp){ width="420" }

```dart
ElevationChart(
  profile: profile,
  distanceOnRoute: controller.state?.distanceOnRoute,
)
```

A profile belongs to its route. Request a new one when `controller.route` changes, such
as after a wrong turn.

Stadia Maps has the same service, and needs a header:

```dart
ValhallaElevationService(
  url: Uri.parse('https://api.stadiamaps.com/elevation/v1?api_key=YOUR_KEY'),
  headers: const {'Content-Type': 'application/json'},
)
```
