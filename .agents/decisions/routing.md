# Routing services

- **The engine requests the routes itself**, with a class for each service. Ferrostar
  only builds the request in its core, and each of its SDKs sends it, because every
  platform has another HTTP client. `package:http` works on all of ours.
- **A new route comes from a function.** `RoutingService.reroute` has the right
  signature, and a function also allows to ask the user.
- **A backup is a routing service made of others**, so that the controller and the app use it
  like any other. `RoutingService` has no HTTP for that reason, and `HttpRoutingService`
  is the base of the classes for servers. A service without a route has not failed: the
  others use the same roads, and would only cost another request.
- **No default server.** The public ones are for light use, and an app would rely on
  one without knowing it.
- **The options of a service are plain maps.** They differ between the services and
  change with their versions, and classes for them would always be behind.
- **The direction of travel is only sent from 2 m/s on.** The GPS reports a random one
  for a user who stands.
- **The cache is an object that services share, and off by default.** An app creates a
  new service for other options, and wants the routes of the old one back. Routes with
  live traffic get old, so an app has to choose to keep them.
- **The key of the cache is the whole request with its headers.** So it can't miss an
  option.
- **New routes during a trip are not cached.** They start at an exact position, so
  nobody asks for them again, and they would push out others.
- **Valhalla gets its JSON as plain text.** Browsers send a preflight request before
  JSON, and Valhalla doesn't answer it.
- **The reader of a response gets the requested points.** OSRM doesn't tell which
  points the route only passes through, nor where they are on its line.
- **Such a point counts as passed at the end of its segment.** A new route would skip
  it if that happened too early.
- **Each service reads its own errors.** GraphHopper has one code for all, so only the
  text tells that there is no route.
- **Elevations are a request of their own.** The OSRM format has none, also from
  Valhalla (checked with `elevation_interval`). We send points along the route with
  the same distance between them, so the profile fits to any route and service, and a
  long route stays a small request.
- **Traffic lights are a request of their own too.** Valhalla only has them in
  `trace_attributes`, and OSRM has none. Valhalla knows no stop signs or signs to give
  way. The request sends the line of the route, so it works with any service.
- **The lights of one junction count as one.** Valhalla reports each of them, and the
  icons would lie on top of each other.
- **Traffic lights and signs are places along the route**, not coordinates. So the
  ones behind the user are easy to leave out, and they always lie on the line.
- **Climbs below 10 m don't count**, as the noise of the data would add up. With 3 m,
  the road up to the Maloja Pass got 123 m of descent instead of 63 m.
- **Stadia Maps has no class**, as `ValhallaService` only needs its address and the
  content type of JSON, which the docs of Stadia Maps use.
- **No service whose terms need its own SDK or exclude navigation**, as an app couldn't
  use the class. Checked in January 2027:
    - Mapbox: mobile apps have to use its SDKs (Product Terms, 2.9.1).
    - TomTom: no guidance through each turn without a separate contract (2.1).
    - Stadia Maps: no navigation with voice or lanes on routes that use traffic, and
      none on the screen of Android Auto or CarPlay (30.2.1). The other routes are fine.
    - GraphHopper allows navigation software, and MapTiler doesn't exclude it.
- **MapTiler gets one spoken instruction for each maneuver**, 7 to 15 seconds
  before it, depending on the speed. It
  sends the texts, but no voice instructions. We don't add the distance to the text,
  as that needs a translation for each language.
- **`GraphHopperService`, `MapTilerService` and the address of Stadia Maps are not
  tested against a server**, as that needs a key. The test of MapTiler reads the example
  of its documentation.
- **Traffic comes from a function that gets the route and returns it with the traffic**, as
  each source has other data. The controller keeps the route from before, so that a delay
  doesn't count twice.
- **The reports of the autobahns are matched by their line and its direction.** The other
  direction is only 6 to 20 m away. In January 2027, most lines had the same points as
  Valhalla, and the warnings were up to 10 m off.
- **The times of reports come from their German text.** The fields only have the start, and
  not for works at night, which have several times. A closure without a start
  and with a text that we can't read is left out, as it would close the road all day.
- **All autobahns of a route come from `trace_attributes`.** Valhalla joins two of them in one
  step with the number of the first, and a list of where each autobahn is would need updates.
  It is an optional function, as it costs a request per route and OSRM doesn't need it.
- **Nearest road, order of stops and track matching are classes of their own**, as not every
  routing service has them, and an app can use another server for them.
- **The legs of a matched track are joined by us.** Each location is a stop otherwise. OSRM can
  do it with `waypoints`, and only then counts the exits of roundabouts right, but refuses
  the request if the track has a gap. So we ask that way first. Points that the
  best order of stops only passes through need the same.
- **A turn where two legs meet comes from the angle of the line**, as no service sends one
  there.
- **A track is thinned out by distance and sent without times.** The locations of a user who
  stands tell nothing, and the times could only split the track.
- **A long track is sent in parts that share a location**, as servers limit the locations
  and the distance. The alternative is fewer locations, and OSRM then lost up to a quarter
  of the track.
- **Lines are compared every 100 m, and can be elsewhere for 300 m.** Reports are up to
  65 km long and a route can use any part of them, and where lanes split, some points are
  on the other ones.
