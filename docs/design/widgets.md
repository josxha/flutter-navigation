# Widgets

`NavigationOverlay` has everything above the map, with a layout for phones and one
for wide screens. `NavigationOverlay.coveredBy` tells how much of the map it
covers. Its parts also work on their own, for a layout of yours.

## Before the trip

`RouteList` shows the routes to choose from:

![Three routes with their time and distance](../images/route-list.webp){ width="420" }

## Instructions

`InstructionBanner` shows the next maneuver with its distance and lanes:

![The next maneuver, with the lanes to take](../images/instruction-banner.webp){ width="420" }

`StepList` shows the maneuvers after it:

![The next maneuvers of the route](../images/step-list.webp){ width="420" }

`ManeuverIcon` is only the arrow of a maneuver, and `LaneGuidance` only the lanes:

![The arrows of some maneuvers](../images/maneuver-icons.webp){ width="420" }

## Trip

`TripProgressBar` shows the time of arrival, and the time and distance left:

![The progress of the trip](../images/trip-progress.webp){ width="420" }

`ElevationChart` shows the climbs of the route, see [Elevations](../services/road-data.md#elevations).

## Speed

`Speedometer` shows the speed of the user, and `SpeedLimitSign` the speed limit, if the
[routing service](../services/index.md#routing-services) sends it. The overlay uses the sign of the
country: those of the United States and Canada there, and the round one everywhere else. `NavigationStyle.speedLimitDesign`
sets one for all:

![The speed and the speed limit, with both signs](../images/speeds.webp){ width="420" }

Above the limit, the speed has the `speedingColor` of the style.
