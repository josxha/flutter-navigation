# Engine

Ferrostar is the reference for the behavior (`common/ferrostar` in
[stadiamaps/ferrostar](https://github.com/stadiamaps/ferrostar), read at version
0.61.0). This file says what we take from it, and what we do differently.

## Taken from Ferrostar

- **Routes in the OSRM format**, with banner and voice instructions, lanes,
  incidents and annotations such as speed limits. OSRM, Valhalla and GraphHopper
  return it.
- **A trip state after each location**: progress, instructions, off-route and the
  location on the route.
- **When to show and say an instruction**: the last one whose distance to the
  maneuver is reached, 5 m early at most.
- **No instructions while the user is off the route.** The distance to the next
  maneuver means nothing there.
- **Off the route from 50 m**, and not with a location that is less accurate than
  15 m. An app can change both, or replace the rule.
- **Off-route and rerouting are separate.** The engine reports the first, and the
  app decides on the second.
- **The direction of the road goes from 5 m behind to 15 m ahead**, as in the
  Android SDK. It turns smoothly in curves. The arrow and the camera use it.

## Different from Ferrostar

- **The route is one line, and progress is a distance along it.** The current
  step follows from the distance. Ferrostar keeps a current step, and conditions
  decide when it ends. If no location arrives near a maneuver, the step never
  ends: with a gap of 40 m around one, it stayed on that step until the
  destination. A trip can also start in the middle of the route this way.
- **Steps, waypoints, incidents and annotations refer to points of that line** by
  index, instead of each having a line of its own.
- **Each location is matched near the last place first.** If the user is off the
  route there, the rest of the route comes next. The expected distance and the
  direction of travel count too. Without them, the progress jumps where the route
  overlaps itself, for example after a U-turn.
- **A place past an unvisited stop is off the route**, so that the next route still
  leads to the stop.
- **A location at the start of a round trip doesn't count as the destination**,
  even if it fits better there.
- **A step only comes back if the user goes back 30 m.** Otherwise, the
  instructions change back and forth at a maneuver.
- **The wrong direction counts as off the route**, from 50 m back along the route.
  The user stays on the line then, so the distance to it tells nothing. The place where
  the user turned is the start, as the error of the GPS adds up otherwise. It only ends
  when the direction fits again, as the user goes across the route at each corner.
- **The direction of a slow user is the one from an earlier place**, at least 5 m or the
  accuracy away. The GPS reports a random one below 2 m/s, and a pedestrian moves less
  than its error between two locations.
- **Off-route is checked with the new location.** Ferrostar checks the one before.
- **Without GPS, the position moves on with the last speed** by default, for 2 minutes
  at most and marked as estimated. `PositionEstimation` is sealed, so that other ways
  can follow. Locations that are less accurate than 50 m count
  as no GPS, as phones report such ones in tunnels. The session has no timer, so
  it stays a plain calculation. The controller calls for the estimates.
- **In a tunnel, the estimate goes on up to its end without a time limit**, as no signal is
  normal there. After the end, only the usual limit counts: it goes on if the tunnel took less
  than that, as a device needs some seconds to find the signal again, and a stop at each exit
  would be wrong for most users. Tunnels with other names
  often follow each other directly, so they count as one (`stretchAt`).
- **Special roads are `sections` with a distance**, not a part of the annotations. They are
  far fewer than the segments, and each one has a start, an end and maybe a name. The lists are
  flat for all types, so that a new type is no break.
- **Toll booths are traffic controls**, as they are a place along the road with an icon. Gantries
  are left out, as the user doesn't stop there.
- **An estimate never changes the trip.** The next location continues from the
  last measured place.
- **The time left comes from the durations of the road segments** if the routing
  service sends them, scaled to the duration of the step. Ferrostar spreads the
  duration of a step evenly.
- **Plain OSRM responses get banners made from their maneuvers.** Ferrostar shows
  nothing for them. An app would otherwise have to do that for each OSRM server. The lanes
  come 400 m before the maneuver, as Valhalla does, because OSRM only knows those at it.
  Its modifier is from the angle of the road and the directions of a lane are from the signs, so
  the closest direction lights up.
- **A recording only has the locations.** The same route and locations always give the
  same states. A new route during the trip is not in it, as the engine doesn't keep the
  responses of the services.
- **A saved trip doesn't include the route**, which can have megabytes and never
  changes. The app saves the response of the routing service once.
- **The last instruction is spoken at the arrival at the latest.** The trip ends 30 m
  before the destination, and the distance of that instruction can be shorter.
- **Spoken instructions have no id.** The state returns the same object until the
  next one, and that also works after a new route.
- **Distances use a sphere everywhere.** Ferrostar also uses an ellipsoid for the
  direction of the road, which needs much more code for less than half a degree.
