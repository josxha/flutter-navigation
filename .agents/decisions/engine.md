# Engine

Ferrostar is the reference for the behavior (`common/ferrostar` in
[stadiamaps/ferrostar](https://github.com/stadiamaps/ferrostar), read at version
0.61.0). This file says what we take from it, and what we do differently.

## Taken from Ferrostar

- **Routes in the OSRM format**, with banner and voice instructions, lanes,
  incidents and annotations such as speed limits. OSRM, Valhalla, GraphHopper and
  Mapbox return it.
- **A trip state after each location**: progress, instructions, off-route and the
  location on the route.
- **When to show and say an instruction**: the last one whose distance to the
  maneuver is reached, 5 m early at most.
- **No instructions while the user is off the route.** The distance to the next
  maneuver means nothing there.
- **Off the route from 50 m**, and not with a location that is less accurate than
  15 m. Both can be changed.
- **An app can replace the rule for off-route** with its own Dart class.
- **A trip can be saved and resumed** after a restart of the app. Its state is
  immutable and converts to JSON.
- **Off-route and rerouting are separate.** The engine reports the first, and the
  app decides on the second.

## Different from Ferrostar

- **The route is one line, and progress is a distance along it.** The current
  step follows from the distance. Ferrostar keeps a current step, and conditions
  decide when it ends. If no location arrives near a maneuver, the step never
  ends: with a gap of 40 m around one, it stayed on that step until the
  destination. A trip can also start in the middle of the route this way.
- **Each location is matched near the last place first**, and the rest of the
  route comes second. The expected distance and the direction of travel count
  too. Without them, the progress jumps where the route overlaps itself, for
  example after a U-turn.
- **Off-route is checked with the new location.** Ferrostar checks the one before.
- **The time left comes from the durations of the road segments** if the routing
  service sends them. Ferrostar spreads the duration of a step evenly.
- **Distances use a sphere everywhere.** Ferrostar also uses an ellipsoid for the
  direction of the road, which needs much more code for less than half a degree.
