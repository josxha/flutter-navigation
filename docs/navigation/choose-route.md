# Choose a route

`RoutePreview` is the screen before the trip. It shows all routes, each with how much longer
or shorter it takes than the selected one. A tap on a route selects it:

![Three routes to choose from, with the elevations](../images/preview.webp){ width="280" }

```dart
RoutePreview(
  routes: routes,
  mapStyle: mapStyle,
  onStart: (route, alternatives) => controller.start(
    NavigationSession(route),
    locations,
    alternatives: alternatives,
  ),
)
```

Each route has a note about restricted roads, tolls, ferries and motorways, if the
[routing service](../services/road-data.md#tunnels-tolls-and-borders) knows them. `notes` changes
them, and an empty list leaves them out.

Show a `NavigationView` after that. `onSelected` tells when the user selects another route, for
example to load its [`elevations`](../services/road-data.md#elevations).

For a [panel of your own](../design/customize.md#your-own-widgets), pass a `panel`:

```dart
RoutePreview(
  // …
  panel: .custom(
    builder: (context, data) => MyPanel(
      route: data.selected,
      onStart: data.onStart,
    ),
  ),
)
```

On a map of your own, use `RouteSelectionLayer` in `MapLibreMap.children`, and
[`RouteList`](../design/widgets.md) for the panel.
