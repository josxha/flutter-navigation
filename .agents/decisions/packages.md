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
- **What runs on every platform in pure Dart belongs in the packages.** Each app
  would have to write it again otherwise. That includes requests to routing
  services, with `package:http`.
- **No data is tied to one source.** Routes, elevations, traffic lights and the like can
  come from any service, from different ones at once, or from the app. So each kind has
  a plain class without a trace of its source, and a base class if it comes from a
  server. The controller takes functions and streams, never a service.
- **How an app stores routes is up to the app.** The packages return plain objects with
  public constructors, and take them back, also for a trip without a connection. There is
  no format of our own to keep compatible.
- **No routing on the device**, neither with Valhalla nor on the tiles of the map. Tiles
  have no forbidden turns, speed limits or lanes, and it would be a second product.
- **What needs a plugin with native code is up to the app**, such as GPS, speech and
  running in the background. Not every app wants the same plugin. The packages take
  streams and callbacks, and the example shows an implementation.
- **JSON is read by hand, without `json_serializable`.** The readers turn responses
  into other classes, and accept what each service leaves out. Generated classes would
  come on top of that. A package with many plain classes can decide differently.
- **No design library in the packages.**
- **`navigation_engine` has its own `GeoPoint` instead of `Geographic` of
  geobase.** One type is not worth a dependency that adds six packages for apps
  with another map. `maplibre_navigation` converts between the two.
- **New values of enums and new variants of sealed classes are no breaking change.**
  So use them for settings where more choices can come later, instead of several
  parameters that exclude each other. The docs tell users to have a default case.
- **Every behavior can be changed and turned off.** An app should not have to copy a
  widget because of one part.
- **Dart 3.13 and Flutter 3.47 are the minimum**, the same as `maplibre`.
- **BSD-3-Clause.** Ferrostar has the same license, which asks for its copyright
  notice with ported code. So it is in the `LICENSE` of `navigation_engine`, and
  each ported file names Ferrostar at the top. Port code into another package only
  with the same two notices. Ideas need none. The lines of hyphens in the file
  separate the licenses for the license page of Flutter.
- **No code from `turn_by_turn` on pub.dev**, which is GPLv3.
