# Traffic

![Traffic on the route, with an alert](../images/traffic.webp){ width="280" }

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
user gets [alerts](../navigation/alerts-and-voice.md#alerts) for what is ahead at that time.

`reports` chooses what to load. Each kind is a request for each autobahn on the route.
The texts are in German.

The data comes from the [Autobahn GmbH](https://www.autobahn.de), and needs no key. We
found no terms of use for its API, so ask them before you rely on it in an app.

If a request fails, the route still gets what the other ones returned.

## All autobahns from Valhalla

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

## Another source

For another source, extend `TrafficService` or pass any function. `addTrafficReports` finds
where the reports are on the route, and adds their delays, traffic and incidents. Check
first if the terms of the source allow navigation.

## New traffic during a trip

A routing service can send traffic with its routes. If the controller [asks for new
alternatives](../navigation/controller.md#alternatives) and the answer has the current route with
traffic, the route gets its times, traffic, speed limits and incidents. `updatesTraffic: false`
keeps the old ones.

`updateRoute` does the same with data of your own. The user can get another route while you
load it, so check for that:

```dart
final route = controller.route!;
final traffic = await loadTraffic(route);
final current = controller.route;
if (current != null && current.hasLineOf(route)) {
  controller.updateRoute(current.copyWith(annotations: traffic));
}
```

If you also pass `requestTraffic`, copy `controller.routeWithoutTraffic` instead of `route`, as the controller then adds
its traffic again.

An answer with traffic replaces your data, so turn `updatesTraffic` off if the routing
service has its own. The alternatives keep their times. Pass traffic for them too, in
`requestRoute`, to compare them fairly.
