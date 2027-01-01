# Controller, widgets and map

## Controller

- **The controller takes a session and a stream.** All settings of a trip are in
  the session, so the controller repeats none of them.
- **The controller remembers which instructions the user heard.** An estimate can be
  ahead of the next location. The same instruction would come twice without that.
  It forgets them off the route, as the user needs them again after that.
- **The time since the last location comes from `package:clock`**, not from the
  timestamps. The clock of the GPS can differ from the one of the device, and tests
  can move the time. The package comes with `flutter_test` and has no dependencies.
- **Rerouting needs 10 seconds and 50 meters between two requests.** From the same
  place, the answer would be the same. Public servers also limit requests.
- **The location type is called `DeviceLocation`.** `maplibre` exports a
  `UserLocation`, and an app would have to hide one of them in each import.

## Widgets

- **All texts are in `NavigationLabels`, and all colors in `NavigationStyle`.** The
  widgets use no theme, as there is no design library.

## Map

- **The user moves along the route instead of straight from one location to the
  next**, as in the Android SDK of Ferrostar. `UserLocationLayer` of `maplibre` can't
  do that, so `NavigationLayer` has an arrow of its own.
- **The arrow lies flat on the map**, also as on Android. The map turns an upright
  icon by the direction of east on the screen, which is up to 12 degrees off at a
  pitch of 50.
- **The arrow is a source and a layer of the style, with `synchronousTiling`.** The
  `layers` of a map show a change some frames late, so the camera would turn before
  the arrow does.
- **The arrow is half transparent while the position is estimated.**

## Example app

- **The example uses the public servers of FOSSGIS**, as they need no key. Their
  [terms](https://www.fossgis.de/arbeitsgruppen/osm-server/nutzungsbedingungen/)
  allow 10 requests per minute on average over all users. So the app keeps routes in
  memory, and the first route is an asset.
- **The instructions of the example have no voice with OSRM**, which sends no texts
  for it.
