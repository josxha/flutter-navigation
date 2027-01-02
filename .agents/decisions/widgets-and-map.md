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
- **Other stops need a new request instead of a change of the route.** The services decide
  about the way to a stop. Until the answer arrives, the trip goes on, and there is no
  other request if the user leaves the route.
- **The wait for a new route doubles from the second error in a row on.** The first error is
  often only a bad connection. Later ones can mean that the server has too much to do.
- **Errors of `changeWaypoints` go to its caller**, not to `onError`. The user waits for the
  answer, and the app knows where to show it.
- **A drive without a route has no `TripState`**, as nearly all of it is about the route.
- **The GPS is only lost if the user was moving.** Some devices send no locations while
  the user stands.
- **The user can take an alternative by driving along it.** The controller compares the
  location with the alternatives before it requests a new route. It doesn't change back
  from one that doesn't fit, but requests a route then.
- **The time of an alternative is compared with the current route of the same answer**, if
  it has that one, as the traffic can be different by now.
- **The trip takes the times and the traffic of that answer, but not its line and its
  instructions.** The user has heard the instructions, and the map would draw the same
  road again. Two answers can have other points for the same way, so the data goes over by
  the distance. The same geometry object means the same way (`hasLineOf`), which the map
  and the session rely on. An answer without traffic changes nothing, as the data can be
  from another source.
- **The time decides about incidents when the app asks for the alerts**, not when the route
  arrives. A trip can take hours, and road works start and end meanwhile.
- **`GpsSignal.tunnel` also covers 200 m after a tunnel**, as a device needs some time to find
  the signal again.
- **Toll booths stay when another service sends the traffic controls**, as
  `ValhallaTrafficControlService` only knows traffic lights.
- **`findAlerts` gets the route with the traffic controls of the other service**, so that the
  alerts and the map are about the same toll booths.
- **Events come after the listeners are notified**, so that a callback sees the new state
  everywhere. It can also end the trip, which drops the events after it.
- **An alert is no instruction.** It has no place in the steps, and can come from another
  source. The overlay shows it where the name of the road is, as a phone has no more space
  for it. A weak GPS signal is more important, and hides it.
- **There is no voice for alerts in the packages.** `onEvent` has them for the app, which
  decides if and when to speak between the instructions.
- **An alternative starts where it is more than 15 m away from the route.** Two answers
  of a service can have slightly different lines for the same road.
- **Before the trip, the label of a route is where it is farthest from the others**, as the
  map shows the whole routes. During the trip, it is close to the fork, as the camera follows
  the user.
- **The location type is called `DeviceLocation`.** `maplibre` exports a
  `UserLocation`, and an app would have to hide one of them in each import.

## Widgets

- **Parts to hide are a set of `NavigationPart`**, not a `bool` for each. One value
  goes through all widgets, and a new part needs no new parameter.
- **Widgets of the app come in a sealed `PartDesign`**, `.standard()` or `.custom(…)`, so that
  another kind can follow without a break. It has no `.hidden()`, as `NavigationPart` is the
  one way to hide. All parts of a screen get the same data object, so there is only one to learn.
- **A widget of the app tells its `height`.** With the measured one, the map would
  move whenever the instruction gets a second line. The preview measures its panel, as its map
  stands still.
- **The speed is red by the rounded numbers that the user sees.** Otherwise, 50 of 50
  could be red.
- **The sign of the speed limit follows the country, not the units**, as the driver compares it with
  those at the road. The United States and Canada have signs of their own here.
- **The name of a country is its code**, as names for all languages would need a big table. An app
  that has one overrides `NavigationLabels.country`.
- **The translations are classes in Dart.** The widgets have about 30 short texts.
  ARB files and `intl` would add a dependency and generated code, and each app would
  have to add a delegate. The only number with decimals is a distance.
- **The language is a parameter.** The instructions of the routing service have a
  language too, and the app has to ask for the same one.
- **All texts are in `NavigationLabels`, and all colors in `NavigationStyle`.** The
  widgets use no theme, as there is no design library. The colors of road signs are
  the exception, as the law sets them.
- **The text of the overlay grows by 30 % at most.** With more, a phone has no space
  for the map. The parts that don't fit leave out the less important ones.
- **The panels beside the map are at the left in every language**, so that the map
  knows its free area without the language.
- **Screen readers announce the maneuver, but not the distance.** The distance
  changes every second near a turn, and would talk over the voice.

## Map

- **The user moves along the route instead of straight from one location to the
  next**, as in the Android SDK of Ferrostar. `UserLocationLayer` of `maplibre` can't
  do that, so `NavigationLayer` has an arrow of its own.
- **The arrow of the user lies flat on the map**, also as on Android. The map turns an upright
  icon by the direction of east on the screen, which is up to 12 degrees off at a
  pitch of 50.
- **The camera follows the arrow in a turn 0.8 seconds later**, as a spring without swinging.
  Both together turned the whole map from one frame to the next: in a right-angled turn at
  30 km/h, the camera sped up with 530 degrees/s², and with the delay with 33. The arrow is up
  to 30 degrees away from the top then. A longer delay hides the road after the turn.
- **The arrow of the user is a source and a layer of the style, with `synchronousTiling`.** The
  `layers` of a map show a change some frames late, so the camera would turn before
  the arrow does.
- **The arrow at the next maneuver is made of lines in meters**, not of an icon. It
  lies on the road at each pitch, and needs no image.
- **The camera shows 12 seconds of the road ahead, or up to the next maneuver if that
  is closer.** A phone shows about 150 m at the zoom 17. By default, the speed is the
  expected one of the road, as the zoom would change at each traffic light with the one
  of the user. The speed limit only lowers it. It is for cars, and Valhalla also sends it
  to pedestrians.
- **The icons of traffic lights and signs are drawn in code**, so the package has no
  image assets. They stand above their place, to not cover the route.
- **The circle of the accuracy is a polygon in meters in the source of the arrow**, so that
  it is right at each zoom and pitch, and moves in the same frame.
- **The dark look in tunnels is off by default and keeps the map**, as a new style needs a
  connection, which a tunnel may not have. Tunnels below 300 m don't count, or the screen flickers
  in each underpass.
- **The arrow of the user is half transparent while the position is estimated.**

## Example app

- **The example uses the public servers of FOSSGIS**, as they need no key. Their
  [terms](https://www.fossgis.de/arbeitsgruppen/osm-server/nutzungsbedingungen/)
  allow 10 requests per minute on average over all users. So the app keeps routes in
  memory, and the first route is an asset. The app shows no email
  address of the operator.
- **The app and the voice have one language**, the one of the device until the user
  chooses another. `MaterialApp.locale` is the only place that has it. A missing
  translation is a compile error, as each language is an `AppTexts` with all texts.
- **The first example is in an English speaking country**, as the app starts in English.
  Each example uses the units of its country, also for the voice.
- **The example has made-up traffic too, and none by default**, as the free servers
  have none, the autobahns are only in Germany, and nobody should take it for real. It depends on the place only, so that a
  new route has the same traffic on the same road.
- **The first example is long enough for alternatives**, as Valhalla has none for short routes.
- **One example goes through the Mont Blanc tunnel**, as it has a toll booth, a long tunnel and a
  border within 20 km.
- **The example shows errors in a card that stays until the user closes it**, and no toasts,
  which disappear before one can read them.
- **The stops of the example are changed in a card with its own button.** Nobody finds a
  long press on the map. A tap adds a stop only while the card is open.
- **The debug menu of the example has what goes wrong on a real trip**, as a simulation
  never misses a turn or loses the GPS by itself.
- **The car to drive is made of `fill-extrusion` blocks.** The map draws them with the
  right perspective and at the height of the terrain, which a widget or an icon can't
  do. They grow with the distance of the camera, as a car of the real size is too small.
- **With the car, the camera follows the car and not the place on the route.** The
  navigation keeps the user on the route until they are clearly away from it, and gets
  one location per second. Nobody could steer with that. So `DriveView` builds its
  screen from `NavigationLayer` and `NavigationOverlay`.
- **The instructions of the example have no voice with OSRM**, which sends no texts
  for it.
