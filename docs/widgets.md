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
seconds.

### A new route

Pass `requestRoute`, and the controller calls it when the user leaves the route:

```dart
NavigationController(
  requestRoute: (from, waypoints) async {
    final response = await requestFromMyRoutingService(from, waypoints);
    return NavigationRoute.parseOsrm(response).first;
  },
)
```

It waits at least 10 seconds and 50 meters between two requests, and gives up a
request after 30 seconds. Change that with `rerouteInterval`, `rerouteDistance` and
`rerouteTimeout`. Return null to keep the current route.

`replaceRoute` changes the route at any time, for example to add a stop.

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

_© [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors,
[VersaTiles](https://versatiles.org)_

`NavigationOverlay` has everything above the map, with a layout for phones and one
for wide screens. `NavigationOverlay.coveredBy` tells how much of the map it
covers. Its parts also work on their own:

| Widget              | Shows                                                       |
|---------------------|-------------------------------------------------------------|
| `InstructionBanner` | The next maneuver with its distance and lanes               |
| `StepList`          | The maneuvers after it                                      |
| `SpeedLimitSign`    | The speed limit of the road                                 |
| `TripProgressBar`   | The time of arrival, and the time and distance left         |
| `ManeuverIcon`      | The arrow of a maneuver                                     |
| `LaneGuidance`      | The lanes of a road, and which of them to take              |

### Colors

`NavigationStyle` sets the colors and the text style. `NavigationStyle.dark` fits
dark maps. `copyWith` changes single values of a style.

### Languages and units

The instructions come from the routing service, which usually takes a language.
Extend `NavigationLabels` for the other texts:

```dart
class GermanLabels extends NavigationLabels {
  @override
  String get arrived => 'Ziel erreicht';
}
```

`NavigationLabels(units: .imperial)` shows miles, feet and mph.

### Speed limits

The overlay shows the speed limit if the routing service sends it. Valhalla does
with this in the request:

```json
"filters": {
  "action": "include",
  "attributes": ["shape_attributes.speed_limit"]
}
```

`NavigationStyle(speedLimitDesign: .unitedStates)` shows the American sign, and
`showsSpeedLimit: false` none.
