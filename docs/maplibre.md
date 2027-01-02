# On a MapLibre map

`maplibre_navigation` shows the route and the user on a
[MapLibre](https://pub.dev/packages/maplibre) map, and moves the camera.

![Navigation on a wide screen](images/wide.webp)

## The whole screen

`NavigationView` has the map and all [widgets](widgets.md#widgets) above it. Its
[`zoom`](#zoom), `pitch` and `alignment` set the camera while it follows the user.
[`hidden`](widgets.md#hide-parts) leaves out parts of it. `mapChildren` adds
widgets and layers of your own to the map.

### Zoom

By default, the camera shows more of the road ahead on fast roads, and zooms in to the
next maneuver while it comes closer:

| `zoom`                                | The camera                                       |
|---------------------------------------|--------------------------------------------------|
| `.dynamic()`                          | Uses the expected speed, up to the speed limit   |
| `.dynamic(speed: .user)`              | Uses the speed of the user                       |
| `.dynamic(speed: null)`               | Uses only the next maneuver                      |
| `.dynamic(showsManeuver: false)`      | Uses only the speed                              |
| `.fixed(17)`                          | Keeps the same zoom                              |

`min` and `max` limit the dynamic zoom, and `lookAhead` is the time of the road ahead
that it shows.

### Alternatives and traffic

The map shows the [alternatives](widgets.md#alternatives) with the difference of their
time. A tap on one changes to it. `onAlternativeTap` replaces that, for example to ask
the user first.

With [traffic](routing.md#traffic), the route shows it in other colors.

### Choose a route before the trip

`RouteSelectionLayer` shows several routes on a map of your own, each with how much longer or
shorter it takes than the selected one. A tap on a route selects it:

```dart
MapLibreMap(
  children: [
    RouteSelectionLayer(
      routes: routes,
      selected: selected,
      onSelected: (route) => setState(() => selected = route),
    ),
  ],
)
```

Then start with the selected route, and pass the others as
[alternatives](widgets.md#alternatives). Without this layer, `RouteAlternative.of` has
the differences.

### Traffic lights and signs

The map shows the [traffic lights and signs](routing.md#traffic-lights-and-signs) ahead
of the user from the zoom 13.5 on.

### Accuracy

A circle around the user shows how accurate the location is. Hide it with
`NavigationPart.accuracy`. Without a signal, there is none.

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
