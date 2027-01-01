# Routing services

- **The engine requests the routes itself**, with a class for each service. Ferrostar
  only builds the request in its core, and each of its SDKs sends it, because every
  platform has another HTTP client. `package:http` works on all of ours.
- **The controller takes a function, not a service.** `RoutingService.reroute` has
  the right signature, and a function also allows to ask the user.
- **No default server.** The public ones are for light use, and an app would rely on
  one without knowing it.
- **The options of a service are plain maps.** They differ between the services and
  change with their versions, and classes for them would always be behind.
- **The direction of travel is only sent from 2 m/s on.** The GPS reports a random one
  for a user who stands.
- **The cache is an object that services share, and off by default.** An app creates a
  new service for other options, and wants the routes of the old one back. Routes with
  live traffic get old, so an app has to choose to keep them.
- **The key of the cache is the whole request.** So it can't miss an option.
- **`OsrmService` finds the points to pass through on the line of the route.** OSRM
  sends no place for them.
- **`GraphHopperService` is not tested against a server**, as that needs a key.
