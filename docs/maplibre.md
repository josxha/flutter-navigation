# On a MapLibre map

`maplibre_navigation` shows the route and the user on a
[MapLibre](https://pub.dev/packages/maplibre) map, and moves the camera.

![Navigation on a wide screen](images/wide.webp)

_© [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors,
[VersaTiles](https://versatiles.org)_

## The whole screen

`NavigationView` has the map and all [widgets](widgets.md#widgets) above it. Its
`zoom` and `pitch` set the camera while it follows the user. `mapChildren` adds
widgets and layers of your own to the map.

## Your own map

`NavigationLayer` adds the navigation to a `MapLibreMap` of yours:

```dart
MapLibreMap(
  options: myOptions,
  children: [
    NavigationLayer(
      controller: controller,
      camera: camera,
      onCameraChanged: (value) => setState(() => camera = value),
    ),
  ],
)
```

| `camera`    | Shows                                                       |
|-------------|-------------------------------------------------------------|
| `following` | The user, with the direction of travel on top               |
| `overview`  | The whole route                                             |
| `free`      | What the user moved the map to. The layer changes to it itself |

Put a `NavigationOverlay` above the map for the instructions, and pass
`NavigationOverlay.coveredBy` as the `padding` of the map. Then the user stays in
the part of the map that is visible.

## Coordinates

The engine has its own `GeoPoint`, as it works with any map. Convert it with
`point.toGeographic()` and `geographic.toGeoPoint()`.
