# Voice, alerts and events

What the user hears and sees at the right time, and what your app can react to.

## Voice

`onSpokenInstruction` is called once for each instruction, unless `isMuted` is
true:

```dart
NavigationController(
  onSpokenInstruction: (instruction) => myVoice.speak(instruction.text),
)
```

## Alerts

`controller.alerts` has the traffic jams, incidents, toll booths and borders ahead. The overlay shows the next
one in place of the name of the road, from 1000 m before it until the user has passed it.
`alertDistance` changes that, and `NavigationPart.alerts` hides it.

`findAlerts` decides what there is to say about a route. For example, only about
traffic that stands still, toll booths, and places of your own:

```dart
NavigationController(
  findAlerts: (route) => [
    ...RouteAlert.trafficOf(route, minCongestion: .severe),
    ...RouteAlert.tollBoothsOf(route),
    for (final school in schools)
      if (route.distanceOf(school) case final distance?)
        CustomAlert(distance: distance, text: 'School'),
  ],
)
```

## GPS signal

`controller.gpsSignal` is `weak` with inaccurate locations, and `lost` after 10 seconds
without one while the user was moving. The overlay shows both in place of the name of the
road. `gpsTimeout` changes the time.

Inside and shortly after a tunnel, the signal is `tunnel` instead, and there is no warning. This
needs a service that [knows the tunnels](../services/road-data.md#tunnels-tolls-and-borders).
`expectsTunnels: false` turns it off.

## Events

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
