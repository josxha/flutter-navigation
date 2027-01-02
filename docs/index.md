# Flutter Navigation

Turn-by-turn navigation for Flutter in pure Dart, on Android, iOS, macOS,
Windows, Linux and web.

![Navigation on a wide screen](images/wide.webp)

[Get started](get-started/first-navigation.md){ .md-button .md-button--primary }
[Open the demo](demo/){ .md-button }

## What it does

- **Guides the user**: [instructions](design/widgets.md) with lanes and a
  [voice](navigation/alerts-and-voice.md), and a [camera](navigation/map.md) that follows.
- **Finds the way**: [routes](services/routes.md) from Valhalla, OSRM, GraphHopper or MapTiler, a
  [choice](navigation/choose-route.md) before the trip, and a
  [new route](navigation/controller.md#a-new-route) after a wrong turn.
- **Knows the road**: speed limits, [traffic](services/traffic.md),
  [traffic lights, tunnels, tolls and elevations](services/road-data.md).
- **Looks like your app**: [colors and own widgets](design/customize.md), and
  [8 languages](design/languages.md).

![Three routes to choose from](images/preview.webp){ width="32%" }
![Traffic on the route, with an alert](images/traffic.webp){ width="32%" }
![Navigation at night, in German](images/dark.webp){ width="32%" }

## Packages

| Package               | Use it                                                                      |
|-----------------------|-----------------------------------------------------------------------------|
| `maplibre_navigation` | For navigation on a [MapLibre](https://pub.dev/packages/maplibre) map       |
| `navigation_engine`   | With another map. `maplibre_navigation` already contains it                 |

This is an early version, and new ones can change everything.

## Thanks

[Ferrostar](https://github.com/stadiamaps/ferrostar) by Stadia Maps is an open
source navigation SDK with a core in Rust. This project learned a lot from it. It
is not made by the authors of Ferrostar. Some code is ported from it, under the
[license](https://github.com/josxha/flutter-navigation/blob/main/packages/navigation_engine/LICENSE)
of Ferrostar.
