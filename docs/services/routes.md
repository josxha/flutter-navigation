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

The [list of services](index.md#routing-services) shows what you get from each one.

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

## During a trip

Pass `reroute` to the [controller](../navigation/controller.md#a-new-route). It requests a new route
when the user leaves the current one:

```dart
NavigationController(requestRoute: routing.reroute)
```

## Cache

A `RouteCache` keeps routes in memory, for example while the user compares options:

```dart
final cache = RouteCache(maxRequests: 20, maxAge: const Duration(minutes: 10));

ValhallaService(url: url, costing: 'auto', cache: cache)
```

Several services can share one. Without it, each call asks the server. New routes
during a trip are never in it.

## Notes on single services

### Stadia Maps

[Stadia Maps](https://docs.stadiamaps.com/routing/standard-routing) runs Valhalla:

```dart
ValhallaService(
  url: Uri.parse('https://api.stadiamaps.com/route/v1?api_key=YOUR_KEY'),
  headers: const {'Content-Type': 'application/json'},
)
```

Its [terms](https://stadiamaps.com/terms-of-service) (30.2.1) don't allow navigation with
voice or lanes, or on Android Auto and CarPlay, on routes that use traffic. Those have a
`costing` that ends with `_traffic` or `_traffic_premium`, so only use one without voice and
lanes. You get the times with traffic, but not where the traffic is.

### GraphHopper

The free plan of GraphHopper can't start a route in the direction of travel. Pass
`sendsCourse: false` there, or each new route during a trip fails.

### OSRM

OSRM sends no texts. The engine writes the instructions for it from the maneuvers
and the names of the roads, but there is no voice.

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
