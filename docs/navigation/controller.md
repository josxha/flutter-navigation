# During a trip

`NavigationController` gives each location to a [session](../engine.md#follow-the-user),
and notifies its listeners:

```dart
final controller = NavigationController();

controller.start(NavigationSession(route), locations);
```

`controller.state` is the state of the trip. The controller also
[estimates the position](../engine.md#without-gps) when no location arrives for 3
seconds, which `estimateAfter` changes.

## A new route

Pass `requestRoute`, and the controller calls it when the user leaves the route:

```dart
NavigationController(requestRoute: routing.reroute)
```

`routing` is a [routing service](../services/routes.md). You can also pass a function of your
own.

It waits at least 10 seconds and 50 meters between two requests, and gives up a
request after 30 seconds. Change that with `rerouteInterval`, `rerouteDistance` and
`rerouteTimeout`. Return an empty list to keep the
current route.

After two or more errors in a row, the wait doubles each time, up to 1 minute. Change that
limit with `maxRerouteInterval`, or turn it off with `Duration.zero`. Call `retryReroute`
when the connection is back, so that the user doesn't have to wait. For other servers
after an error, see [backup servers](../services/offline.md#backup-servers).

`replaceRoute` changes the route at any time.

## Stops

`changeWaypoints` requests a route over other places, and goes on with it. For example, to
add a stop before the others:

```dart
final change = await controller.changeWaypoints([
  RoutePoint(position: gasStation),
  ...controller.state!.remainingWaypoints,
]);
```

Leave one out to remove it. The trip goes on until the new route arrives, and
`isChangingWaypoints` is true meanwhile. The result tells if the trip has the new route,
if there is none, or if something else changed the trip first.

## Alternatives

Pass other routes to the same destination, and the user can change to them:

```dart
final controller = NavigationController(
  requestRoute: (from, waypoints) =>
      routing.reroute(from, waypoints, alternatives: 2),
  alternativesInterval: const Duration(minutes: 5),
);

controller.start(
  NavigationSession(routes.first),
  locations,
  alternatives: routes.skip(1).toList(),
);
```

`controller.alternatives` are those that the user can still take, with their
`timeDifference`. `chooseAlternative` changes to one of them. If the user just drives
along one, the controller follows it without a request. `followsAlternatives: false`
turns that off.

With `alternativesInterval`, the controller also asks for new ones during the trip.

## Without a route

`startFreeDrive` only follows the user, for example until they choose a destination:

```dart
controller.startFreeDrive(locations);
```

`controller.location` is where the user is, and `start` begins a trip. Use a broadcast
stream to pass the same one to both. The widgets then show the speed and the GPS signal,
and the map follows. For your own map, pass `controller.isFreeDrive` to
`NavigationOverlay.coveredBy`.
