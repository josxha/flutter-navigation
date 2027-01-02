# Data and services

The route, the traffic and everything else can come from different services. This page shows
which service has which data, and the class that asks for it.

## Which data from which service

| Data | From | Class |
|---|---|---|
| [Routes](routes.md), with the names of the roads and the maneuvers | Valhalla, OSRM, GraphHopper, MapTiler | `ValhallaService`, `OsrmService`, `GraphHopperService`, `MapTilerService` |
| [Voice instructions](../navigation/alerts-and-voice.md#voice), [lanes](#routing-services) and speed limits | With the route, if the service has them | The same |
| [Tunnels, toll roads, toll booths, motorways, ferries and borders](road-data.md#tunnels-tolls-and-borders) | With the route, mostly from Valhalla | `ValhallaService` |
| [Traffic jams, road works and closures](traffic.md) | Autobahn GmbH, only for the autobahns in Germany | `AutobahnTrafficService` |
| The [numbers of all autobahns](traffic.md#all-autobahns-from-valhalla) on a route, for their traffic | Valhalla | `ValhallaRoadNumberService` |
| [Times with traffic](routes.md#stadia-maps), but no colors or alerts | Stadia Maps, with limits in its terms | `ValhallaService` |
| [Traffic lights](road-data.md#traffic-lights-and-signs) | Valhalla | `ValhallaTrafficControlService` |
| [Elevations](road-data.md#elevations) | Valhalla | `ValhallaElevationService` |
| [Best order of stops](stops-and-roads.md#best-order-of-stops) | OSRM, Valhalla | `OsrmStopOrderService`, `ValhallaStopOrderService` |
| [Nearest road](stops-and-roads.md#nearest-road) | OSRM, Valhalla | `OsrmNearestRoadService`, `ValhallaNearestRoadService` |
| [Roads of a recorded trip](stops-and-roads.md#roads-of-a-recorded-trip) | OSRM, Valhalla | `OsrmTrackMatchingService`, `ValhallaTrackMatchingService` |

Some data has no service here, so it has to [come from your app](own-data.md):

| Data | Where to get it |
|---|---|
| Stop signs, signs to give way, railway crossings | For example from OpenStreetMap, on a server of yours |
| Traffic outside of the autobahns in Germany | A provider whose terms allow navigation in your app |
| Locations | The GPS of the device, see [A real trip](../get-started/real-trip.md#locations) |
| The voice | A text-to-speech engine, see [A real trip](../get-started/real-trip.md#voice) |
| The map | Any style for [MapLibre](https://pub.dev/packages/maplibre). It can be from another provider than the route |

Nothing here is tied to one source. You can take the route from OSRM, the traffic lights and
elevations from Valhalla, and the speed limits from your own server.

## Routing services

| With the route       | Valhalla | OSRM | GraphHopper | MapTiler |
|----------------------|:--------:|:----:|:-----------:|:--------:|
| Maneuvers            | Yes      | Yes  | Yes         | Yes      |
| Alternatives[^1]     | Yes      | Yes  | Yes         | Up to 3  |
| Voice instructions   | Yes      | No   | Yes         | Yes[^2]  |
| Lanes                | Yes      | Yes  | No          | No       |
| Speed limits         | Yes      | No   | Yes         | No       |
| [Motorways, toll roads, tunnels and ferries](road-data.md#tunnels-tolls-and-borders) | Yes | Depends on the server | No | No |
| Toll booths and countries | Yes | No   | No          | No       |
| Points to pass without a stop | Yes | Yes | No[^3]    | Yes      |
| Needs an API key     | Depends on the server | Depends on the server | Yes, or your own server | Yes |

[^1]: Only between two points, not with stops between them.
[^2]: The engine speaks the instruction of each maneuver shortly before it.
[^3]: Each point is a stop.

**Valhalla** has the most data, so it is a good start. With **OSRM**, there is
no voice. [Stadia Maps](routes.md#stadia-maps) runs Valhalla for you.

There is no default server. Run your own, or use a provider. Public test servers
are for light use only.

## Addresses

The classes for Valhalla and OSRM take the whole address of one service. On a server of your
own, it ends with:

| For                        | Valhalla            | OSRM                   |
|----------------------------|---------------------|------------------------|
| Routes                     | `/route`            | `/route/v1/driving`    |
| Best order of stops        | `/optimized_route`  | `/trip/v1/driving`     |
| Nearest road               | `/locate`           | `/nearest/v1/driving`  |
| Roads of a recorded trip   | `/trace_route`      | `/match/v1/driving`    |
| Traffic lights, and the [numbers of the roads](traffic.md#all-autobahns-from-valhalla) | `/trace_attributes` | No |
| Elevations                 | `/height`           | No                     |

All classes take `headers` for each request, such as an API key, and a `timeout` for the
answer.
