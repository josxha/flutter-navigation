## Unreleased

- Motorways, toll roads, tunnels, ferries, restricted roads and countries along a route, as
  `NavigationRoute.sections` and `countries`.
- Alerts for toll booths and borders.
- No warning about the GPS in tunnels, and the estimated position goes on up to their end.
- `RouteList` tells about restricted roads, tolls, ferries and motorways.
- The lanes of OSRM.
- The speed limit has the sign of the country, with a new one for Canada. `NavigationStyle.speedLimitDesign` is null by
  default, which means that.
- Breaking: `NavigationStyle.speedLimitDesign` can be null, and `GpsSignal`, `RouteAlert` and `TrafficControlType` have new values, which a `switch`
  over them needs.

## 0.1.0-dev.1

- First version with routes in the OSRM format, progress, instructions, off-route,
  an estimated position without GPS, saved trips, recordings and
  simulated drives.
- Without GPS, the position goes on with the last speed or the one of the road, or stays.
- Requests to Valhalla, OSRM, GraphHopper and MapTiler, with an optional cache.
- Backup servers if a routing service fails, and longer waits after repeated errors.
  `retryReroute` ends the wait when the connection is back.
- `RouteList` to choose a route before the trip, and `RouteAlternative.of` to compare them.
- `NavigationDesign` with widgets of your own in place of those of the package.
- `NavigationController` with new routes, alternatives, voice instructions and estimates.
- Notices when the user drives in the wrong direction, and when the GPS is weak or lost.
- Events for reached stops, new routes, the GPS signal and alerts.
- Alerts for traffic jams, incidents and places of your own ahead.
- The time of arrival follows new traffic during a trip.
- Traffic jams, road works, closures and warnings on the autobahns in Germany, without a
  key. `addTrafficReports` puts reports from another source on a route.
- `ValhallaRoadNumberService` finds the autobahns that the steps of Valhalla miss.
- The best order of stops, the nearest road, and the roads of a recorded trip, from OSRM and
  Valhalla.
- Simulated drives that miss a turn.
- Drives without a route, and stops to add or remove during a trip.
- Widgets for the instructions, lanes, speed, speed limit and progress of a trip. Each
  part can be hidden.
- Traffic lights along a route from Valhalla, and traffic signs from your own source.
- Speed limits, traffic, incidents, traffic lights and elevations can also come from
  other services or from your app.
- Elevations along a route from Valhalla, and a chart for them.
- Metric, imperial and nautical units.
- The widgets in German, English, Spanish, French, Italian, Dutch, Polish and
  Portuguese.
