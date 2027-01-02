# Your own data

Nothing has to come from the service that finds the route:

| Data                     | Where to pass your own                                            |
|--------------------------|-------------------------------------------------------------------|
| Routes                   | `requestRoute`, or extend [`RoutingService`](routes.md#other-services)     |
| Traffic lights and signs | `requestTrafficControls`, or extend `TrafficControlService`       |
| Traffic                  | `requestTraffic`, or extend [`TrafficService`](traffic.md)          |
| Speed limits             | `route.copyWith(annotations: …)`, one for each segment            |
| Tunnels, toll roads, countries | `route.copyWith(sections: …, countries: …)`                 |
| Incidents                | `route.copyWith(incidents: …)`                                    |
| Alerts                   | [`findAlerts`](../navigation/alerts-and-voice.md#alerts)                                 |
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
[current route](traffic.md#new-traffic-during-a-trip).
