# Colors and own widgets

Change as much as you like, from a color to the whole screen.

## Colors

`NavigationStyle` sets the colors and the text style. `NavigationStyle.dark` fits
dark maps. `copyWith` changes single values of a style.

![The dark style on a dark map](../images/dark.webp){ width="280" }

## Hide parts

`hidden` leaves out parts of the overlay and of the map:

```dart
NavigationOverlay(
  controller: controller,
  hidden: const {.speed, .zoomButtons},
)
```

`NavigationPart` has all of them. Pass the same ones to `NavigationOverlay.coveredBy`.

## Your own widgets

`design` replaces parts of the overlay with your own widgets:

```dart
NavigationOverlay(
  controller: controller,
  design: NavigationDesign(
    tripProgress: .custom(
      height: 64,
      builder: (context, data) => MyProgress(
        meters: data.state?.distanceRemaining,
        onEnd: data.onEnd,
      ),
    ),
  ),
)
```

![Other colors, and a progress bar of its own](../images/own-design.webp){ width="280" }

The parts are `instructions`, `tripProgress`, `speeds`, `buttons` and `roadName`. The others stay
as they are. `data` has the controller, the callbacks, the style and the labels, and your widget
is built again when the trip changes.

`height` tells the map how much of it your widget covers. Pass the same `design` to
`NavigationOverlay.coveredBy`.

To only change colors and texts, use [`style`](#colors) and [`labels`](languages.md) instead. For
another layout, build your own screen with the [single widgets](widgets.md).
