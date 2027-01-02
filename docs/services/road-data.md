# Road data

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

## Tunnels, tolls and borders

Some [services](index.md#routing-services) send more about the roads with the route:

| `NavigationRoute`  | Content                                                                       |
|--------------------|-------------------------------------------------------------------------------|
| `sections`         | Where the route is on a motorway, a toll road, a restricted road, a ferry or in a tunnel |
| `countries`        | Where it enters a country                                                     |
| `trafficControls`  | The toll booths, next to the traffic lights                                   |

`route.sectionAt(distance, .tunnel)` has the section at a place, and
`route.countryAt(distance)` the code of the country.

Toll roads include those that need a vignette, such as the motorways in Switzerland.

The widgets use them:

- The list of routes tells about [restricted roads, tolls, ferries and motorways](../navigation/choose-route.md).
- Toll booths and borders are [alerts](../navigation/alerts-and-voice.md#alerts), and toll booths
  are on the map too.
- In a tunnel, there is [no warning](../navigation/alerts-and-voice.md#gps-signal) about the GPS,
  and the navigation can have [other colors](../navigation/map.md#tunnels).
- The speed limit has the [sign of the country](../design/widgets.md#speed).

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
