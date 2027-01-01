# Packages

- **Two packages.** `navigation_engine` has all logic and the widgets, and
  `maplibre_navigation` is built on top of it. Apps with another map use the
  first one on its own.
- **`maplibre_navigation` exports `navigation_engine`**, so an app needs one
  dependency and one import.
- **The logic in `navigation_engine` does not import Flutter**, only the
  controller and the widgets do. It stays testable without widgets, and can run
  in another isolate.
- **No native code and no generated bindings.** The same Dart code runs on all
  platforms.
- **No design library and no plugins in the packages.** GPS, speech and requests
  to routing services would add plugins that not every app wants. The packages
  take streams and callbacks, and the example shows an implementation.
- **Dart 3.13 and Flutter 3.47 are the minimum**, the same as `maplibre`.
- **BSD-3-Clause.** Ferrostar has the same license. The first code that is ported
  from it adds its copyright notice to the `LICENSE` of the package, because the
  license asks for that. Ideas need no notice.
- **No code from `turn_by_turn` on pub.dev**, which is GPLv3.
