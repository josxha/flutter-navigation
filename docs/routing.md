# Routes

A routing service finds the route. `navigation_engine` has classes that ask
Valhalla, OSRM, GraphHopper and MapTiler for everything that the navigation needs.

## Request a route

```dart
final routing = ValhallaService(
  url: Uri.parse('https://example.com/route'),
  costing: 'auto',
  language: 'en-US',
);

final routes = await routing.requestRoutes(const [
  RoutePoint(position: GeoPoint(lat: 47.8128, lon: 13.0471)),
  RoutePoint(position: GeoPoint(lat: 47.7947, lon: 13.0498)),
]);
```

The first route is the best one. Ask for others with `alternatives`. Use
`isStop: false` for a point that the route only passes through.

| Class                | Service                                                      | Voice | Speed limits |
|----------------------|--------------------------------------------------------------|-------|--------------|
| `ValhallaService`    | [Valhalla](https://valhalla.github.io/valhalla/)             | Yes   | Yes          |
| `OsrmService`        | [OSRM](https://project-osrm.org/)                            | No    | No           |
| `GraphHopperService` | [GraphHopper](https://www.graphhopper.com/)                  | Yes   | Yes          |
| `MapTilerService`    | [MapTiler](https://docs.maptiler.com/cloud/api/routing/)     | Yes   | No           |

There is no default server. Run your own, or use a provider. Public test servers
are for light use only.

`options` and `parameters` add anything else that a service supports:

```dart
ValhallaService(
  url: url,
  options: const {
    'costing_options': {
      'auto': {'use_tolls': 0},
    },
  },
)
```

[Stadia Maps](https://docs.stadiamaps.com/routing/standard-routing) runs Valhalla:

```dart
ValhallaService(
  url: Uri.parse('https://api.stadiamaps.com/route/v1?api_key=YOUR_KEY'),
  headers: const {'Content-Type': 'application/json'},
)
```

Its [terms](https://stadiamaps.com/terms-of-service) (30.2.1) don't allow navigation with
voice or lanes, or on Android Auto and CarPlay, on routes that use traffic. So don't use a
`costing` that ends with `_traffic` or `_traffic_premium`.

The free plan of GraphHopper can't start a route in the direction of travel. Pass
`sendsCourse: false` there, or each new route during a trip fails.

OSRM sends no texts. The engine writes the instructions for it from the maneuvers
and the names of the roads, but there is no voice.

## Best order of stops

`OsrmStopOrderService` and `ValhallaStopOrderService` find the fastest order of many stops.
The first and the last point stay where they are. Use the same place for both for a round
trip. From 10 points on, OSRM only estimates the best order.

```dart
final service = OsrmStopOrderService(
  url: Uri.parse('https://example.com/trip/v1/driving'),
);

final OrderedRoute(:route, :order) = await service.requestBestOrder(points);
final sorted = [for (final index in order) points[index]];
```

`route` is ready to start. During a trip, pass the sorted points without the first one to
[`changeWaypoints`](widgets.md#stops). For Valhalla, the address ends with
`/optimized_route`.

## Nearest road

`OsrmNearestRoadService` and `ValhallaNearestRoadService` find the road next to a place, for
example to put a point on it that the user tapped:

```dart
final service = ValhallaNearestRoadService(
  url: Uri.parse('https://example.com/locate'),
  costing: 'auto',
);

final road = await service.findNearestRoad(position);
if (road != null && road.distance < 50) {
  print('${road.name} at ${road.position}');
}
```

For OSRM, the address ends with `/nearest/v1/driving`. OSRM returns a road at any distance, so
check it.

## Roads of a recorded trip

`OsrmTrackMatchingService` and `ValhallaTrackMatchingService` find the roads that a track of
the GPS followed, such as a [recording](engine.md#record-a-trip):

```dart
final service = ValhallaTrackMatchingService(
  url: Uri.parse('https://example.com/trace_route'),
  costing: 'auto',
);

final routes = await service.matchTrack(recording.locations);
```

There are several routes if the track has gaps, and none if it follows no roads. A route can
be started like any other, to drive the same way again.

The service sends one location every 30 m, and a long track in parts of `maxLocations`, one
request after the other. The public server of OSRM only takes about 10 at once. A larger
`spacing` needs fewer requests, but then the service can miss roads, or an end of the track.
Compare the length of the routes with the trip. For OSRM, the address ends with
`/match/v1/driving`.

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

## Traffic

`AutobahnTrafficService` adds the traffic jams, road works, closures and warnings of the
autobahns in Germany to a route of any service that sends the numbers of the roads, such
as OSRM and Valhalla:

```dart
final traffic = AutobahnTrafficService();

NavigationController(
  requestRoute: routing.reroute,
  requestTraffic: traffic.addTraffic,
)
```

The controller adds it to each new route and to the alternatives, and again every 5
minutes, which `trafficInterval` changes. Traffic jams make the time of arrival later. The
user gets [alerts](widgets.md#alerts) for what is ahead at that time.

`reports` chooses what to load. Each kind is a request for each autobahn on the route.
The texts are in German.

The data comes from the [Autobahn GmbH](https://www.autobahn.de), and needs no key. We
found no terms of use for its API, so ask them before you rely on it in an app.

If a request fails, the route still gets what the other ones returned.

Valhalla sends only the first number if the road goes straight on as another autobahn,
such as from the A 2 to the A 3 near Oberhausen. The second one has no traffic then. The same
server can send all roads along the route, with one more request for each route:

```dart
final roads = ValhallaRoadNumberService(
  url: Uri.parse('https://example.com/trace_attributes'),
  costing: 'auto',
);

final traffic = AutobahnTrafficService(
  requestRoadNumbers: roads.requestRoadNumbers,
);
```

For another source, extend `TrafficService` or pass any function. `addTrafficReports` finds
where the reports are on the route, and adds their delays, traffic and incidents. Check
first if the terms of the source allow navigation.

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
can also pass your own, see [other sources](#data-from-other-sources).

`controller.trafficControls` has those ahead, with the next one first.

## Data from other sources

Nothing has to come from the service that finds the route:

| Data                     | Where to pass your own                                            |
|--------------------------|-------------------------------------------------------------------|
| Routes                   | `requestRoute`, or extend [`RoutingService`](#other-services)     |
| Traffic lights and signs | `requestTrafficControls`, or extend `TrafficControlService`       |
| Traffic                  | `requestTraffic`, or extend [`TrafficService`](#traffic)          |
| Speed limits             | `route.copyWith(annotations: …)`, one for each segment            |
| Incidents                | `route.copyWith(incidents: …)`                                    |
| Alerts                   | [`findAlerts`](widgets.md#alerts)                                 |
| Elevations               | `ElevationProfile`, or extend `ElevationService`                  |
| Locations                | The stream for `controller.start`                                 |

For example, with signs of your own in addition to the traffic lights of Valhalla:

```dart
NavigationController(
  requestTrafficControls: (route) async => [
    ...await trafficControls.requestTrafficControls(route),
    for (final sign in await loadStopSigns(route))
      if (route.distanceOf(sign) case final distance?)
        TrafficControl(type: .stop, distance: distance),
  ],
)
```

Or with your own speed limits, also for the new routes during a trip. `copyWith` keeps
the other data of the service, such as the traffic:

```dart
Future<NavigationRoute> addSpeedLimits(NavigationRoute route) async {
  final limits = await loadSpeedLimits(route);
  return route.copyWith(
    annotations: [
      for (final (i, limit) in limits.indexed)
        (route.annotations.elementAtOrNull(i) ?? const SegmentAnnotation())
            .copyWith(speedLimit: MaximumSpeed(limit, .kilometersPerHour)),
    ],
  );
}

NavigationController(
  requestRoute: (from, waypoints) async => [
    for (final route in await routing.reroute(from, waypoints))
      await addSpeedLimits(route),
  ],
)
```

During a trip, `controller.updateRoute` changes the data of the
[current route](widgets.md#new-traffic).

## During a trip

Pass `reroute` to the [controller](widgets.md#a-new-route). It requests a new route
when the user leaves the current one:

```dart
NavigationController(requestRoute: routing.reroute)
```

## Without a connection

A trip needs no connection if you load everything before it: the routes with their
alternatives, the [traffic lights](#traffic-lights-and-signs) and the
[elevations](#elevations). How you keep them is up to you, as they are plain Dart objects.
Or keep the responses of the services. Pass the data back to start:

```dart
controller.start(
  NavigationSession(
    route.copyWith(trafficControls: trafficLights),
  ),
  locations,
  alternatives: alternatives,
);
```

If the user leaves the route, the trip goes on once they are back on it, or if they take
one of the alternatives. Without a connection, `requestRoute` can return an empty list to
keep the route.

For the map, download the area around the route with the
[OfflineManager](https://maplibre.org/flutter-maplibre/docs/offline/) of `maplibre`, which is
not on web.

## Errors

| Exception             | When                                                     |
|-----------------------|----------------------------------------------------------|
| `RoutingException`    | The service returned an error or a broken response. `isNoRoute` is true if there is no way between the points |
| `TimeoutException`    | No answer within `timeout`, 20 seconds by default        |
| `ClientException`     | No connection. It is from `package:http`                 |

## Backup servers

`BackupRoutingService` asks the next service if one fails:

```dart
final routing = BackupRoutingService([
  ValhallaService(url: url, costing: 'auto', timeout: const Duration(seconds: 10)),
  MapTilerService(key: 'YOUR_KEY'),
]);

NavigationController(requestRoute: routing.reroute)
```

The services can be different ones. A service that failed comes last for a minute, which
`pause` changes. Keep the object during a trip, as it remembers that.

Use short timeouts. The controller gives up a request after 30 seconds in total, and a
service waits 20 seconds by default.

If a service finds no route, that is the answer, and the others are not asked. If all fail,
you get the first error.

## Cache

A `RouteCache` keeps routes in memory, for example while the user compares options:

```dart
final cache = RouteCache(maxRequests: 20, maxAge: const Duration(minutes: 10));

ValhallaService(url: url, costing: 'auto', cache: cache)
```

Several services can share one. Without it, each call asks the server. New routes
during a trip are never in it.

## Other services

For another service with a response in the OSRM format, extend
`HttpRoutingService`, and create the request in `createRequest`. For another format,
also override `readRoutes`, and create each `NavigationRoute` yourself. Override
`readError` if the service has other error codes. Without HTTP, extend `RoutingService`.

You can also read a response that you have already:

```dart
final route = NavigationRoute.parseOsrm(response).first;
```

Such a response needs the steps, and a geometry with 6 decimals
(`geometries=polyline6`). Pass `polylinePrecision: 5` for one with 5. With the wrong
number, the route is in another place.
