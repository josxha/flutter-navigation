# Controller and widgets

`navigation_engine` has a controller that runs a trip, and widgets that show it.
Both work with any map.

## Controller

`NavigationController` gives each location to a [session](engine.md#follow-the-user),
and notifies its listeners:

```dart
final controller = NavigationController();

controller.start(NavigationSession(route), locations);
```

`controller.state` is the state of the trip. The controller also
[estimates the position](engine.md#without-gps) when no location arrives for 3
seconds, which `estimateAfter` changes.

### A new route

Pass `requestRoute`, and the controller calls it when the user leaves the route:

```dart
NavigationController(requestRoute: routing.reroute)
```

`routing` is a [routing service](routing.md). You can also pass a function of your
own.

It waits at least 10 seconds and 50 meters between two requests, and gives up a
request after 30 seconds. Change that with `rerouteInterval`, `rerouteDistance` and
`rerouteTimeout`. Return an empty list to keep the
current route.

After two or more errors in a row, the wait doubles each time, up to 1 minute. Change that
limit with `maxRerouteInterval`, or turn it off with `Duration.zero`. Call `retryReroute`
when the connection is back, so that the user doesn't have to wait. For other servers
after an error, see [backup servers](routing.md#backup-servers).

`replaceRoute` changes the route at any time.

### Stops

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

### Alternatives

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

### New traffic

If one of these answers has the current route with traffic, the route gets its times, traffic, speed
limits and incidents. So the time of arrival follows the traffic. `updatesTraffic: false`
keeps the old ones.

`updateRoute` does the same with [data of your own](routing.md#data-from-other-sources).
The user can get another route while you load it, so check for that:

```dart
final route = controller.route!;
final traffic = await loadTraffic(route);
final current = controller.route;
if (current != null && current.hasLineOf(route)) {
  controller.updateRoute(current.copyWith(annotations: traffic));
}
```

With `requestTraffic`, the controller [asks for it itself](routing.md#traffic). To add other
data, copy `controller.routeWithoutTraffic` instead of `route`, as the controller then adds
the traffic again.

An answer with traffic replaces your data, so turn `updatesTraffic` off if the routing
service has its own. The alternatives keep their times. Pass traffic for them too, in
`requestRoute`, to compare them fairly.

### Alerts

`controller.alerts` has the traffic jams and incidents ahead. The overlay shows the next
one in place of the name of the road, from 1000 m before it until the user has passed it.
`alertDistance` changes that, and `NavigationPart.alerts` hides it.

`findAlerts` decides what there is to say about a route. For example, only about
traffic that stands still, and about places of your own:

```dart
NavigationController(
  findAlerts: (route) => [
    ...RouteAlert.trafficOf(route, minCongestion: .severe),
    for (final school in schools)
      if (route.distanceOf(school) case final distance?)
        CustomAlert(distance: distance, text: 'School'),
  ],
)
```

### Events

`onEvent` tells what happened during the trip:

```dart
NavigationController(
  onEvent: (event) => switch (event) {
    WaypointReached(:final waypoint) => showStop(waypoint),
    DestinationReached() => showArrival(),
    AlertAhead(:final alert) => myVoice.speak(labels.alert(alert)),
    RouteChanged() || GpsSignalChanged() => null,
  },
)
```

`RouteChanged` has the reason, such as `offRoute`. Each alert comes once, also after a new
route along the same road.
`isMuted` only silences the instructions, so check it before you speak an alert.

### Without a route

`startFreeDrive` only follows the user, for example until they choose a destination:

```dart
controller.startFreeDrive(locations);
```

`controller.location` is where the user is, and `start` begins a trip. Use a broadcast
stream to pass the same one to both. The widgets then show the speed and the GPS signal,
and the map follows. For your own map, pass `controller.isFreeDrive` to
`NavigationOverlay.coveredBy`.

### GPS signal

`controller.gpsSignal` is `weak` with inaccurate locations, and `lost` after 10 seconds
without one while the user was moving. The overlay shows both in place of the name of the
road. `gpsTimeout` changes the time.

### Voice

`onSpokenInstruction` is called once for each instruction, unless `isMuted` is
true:

```dart
NavigationController(
  onSpokenInstruction: (instruction) => myVoice.speak(instruction.text),
)
```

## Widgets

<img src="images/phone.webp" width="280" alt="Navigation on a phone">

`NavigationOverlay` has everything above the map, with a layout for phones and one
for wide screens. `NavigationOverlay.coveredBy` tells how much of the map it
covers. Its parts also work on their own:

| Widget              | Shows                                                       |
|---------------------|-------------------------------------------------------------|
| `RouteList`         | The routes to choose from before the trip                   |
| `InstructionBanner` | The next maneuver with its distance and lanes               |
| `StepList`          | The maneuvers after it                                      |
| `SpeedLimitSign`    | The speed limit of the road                                 |
| `Speedometer`       | The speed of the user                                       |
| `ElevationChart`    | The [climbs](routing.md#elevations) of the route            |
| `TripProgressBar`   | The time of arrival, and the time and distance left         |
| `ManeuverIcon`      | The arrow of a maneuver                                     |
| `LaneGuidance`      | The lanes of a road, and which of them to take              |

### Colors

`NavigationStyle` sets the colors and the text style. `NavigationStyle.dark` fits
dark maps. `copyWith` changes single values of a style.

### Languages and units

The instructions come from the routing service, which usually takes a language.
`NavigationLabels` has the other texts:

```dart
NavigationOverlay(
  controller: controller,
  labels: .forLocale(Localizations.localeOf(context)),
)
```

`forLocale` has German, English, Spanish, French, Italian, Dutch, Polish, and the
Portuguese of Portugal and Brazil. It also uses the units of the country, and its format
of numbers and times, such as `1,2 km` and `14:05` in Germany, and `0.7 mi` and
`2:05 PM` in the United States. On Android and iOS, the device sets the format of times.

Extend `NavigationLabels` for another language, or a translation such as
`GermanLabels` to change single texts:

```dart
class MyLabels extends GermanLabels {
  @override
  String get arrived => 'Da!';
}
```

`units` sets the units yourself:

| `units`          | Distances              | Speeds |
|------------------|------------------------|--------|
| `.metric`        | Meters, kilometers     | km/h   |
| `.imperial`      | Feet, miles            | mph    |
| `.imperialYards` | Yards, miles           | mph    |
| `.nautical`      | Meters, nautical miles | kn     |

`speedUnit` sets another unit for speeds, such as `.metersPerSecond`. Pass the same
`units` to the [routing service](routing.md) for the voice. Most services only know
metric and imperial units, so they use the closest ones.

### Speed

The overlay shows the speed of the user, and the speed limit if the
[routing service](routing.md) sends it. Above the limit, the speed has the
`speedingColor` of the style.

`NavigationStyle(speedLimitDesign: .unitedStates)` shows the American sign.

### Hide parts

`hidden` leaves out parts of the overlay and of the map:

```dart
NavigationOverlay(
  controller: controller,
  hidden: const {.speed, .zoomButtons},
)
```

`NavigationPart` has all of them. Pass the same ones to `NavigationOverlay.coveredBy`.

### Your own widgets

`design` replaces parts of the overlay with your own widgets:

```dart
NavigationOverlay(
  controller: controller,
  design: NavigationDesign(
    tripProgress: .custom(
      height: 64,
      builder: (context, data) => MyProgress(
        meters: data.state?.distanceRemaining,
        onEnd: data.onEnd,
      ),
    ),
  ),
)
```

The parts are `instructions`, `tripProgress`, `speeds`, `buttons` and `roadName`. The others stay
as they are. `data` has the controller, the callbacks, the style and the labels, and your widget
is built again when the trip changes.

`height` tells the map how much of it your widget covers. Pass the same `design` to
`NavigationOverlay.coveredBy`.

To only change colors and texts, use [`style`](#colors) and [`labels`](#languages-and-units) instead. For
another layout, build your own screen with the [single widgets](#widgets).
