# AGENTS.md

Turn-by-turn navigation for Flutter in pure Dart, in a Dart pub workspace.

Every rule and decision is written down in one place only. Change it there, and
link to it instead of repeating it.

## Where the rules are

Read the file of an area before you change it.

| Area                                                  | File                                   |
|-------------------------------------------------------|----------------------------------------|
| Packages, dependencies, licenses                      | `.agents/decisions/packages.md`        |
| The engine: routes, progress, instructions, off-route | `.agents/decisions/engine.md`          |
| Requests to routing services, the cache               | `.agents/decisions/routing.md`         |
| The controller, the widgets, the map, the example app | `.agents/decisions/widgets-and-map.md` |
| Docs site, demo, CI                                   | `.agents/decisions/docs-and-ci.md`     |
| Releases to pub.dev and GitHub                        | `.agents/decisions/releases.md`        |

## Layout

- `packages/navigation_engine`: the engine and the widgets, for any map.
- `packages/maplibre_navigation`: the navigation on a MapLibre map.
- `example/`: the app of both packages, and the demo on the website.
- `docs/`, `zensical.toml`: the docs site. The README files use the screenshots in
  `docs/images/` too.

## Commands

```bash
flutter pub get
dart format .
dart analyze --fatal-infos
cd packages/navigation_engine && flutter test
cd packages/maplibre_navigation && flutter test
cd example && flutter test
cd example && flutter test integration_test/navigation_test.dart -d linux  # or another device
cd example && flutter build web --wasm
pip install zensical && zensical serve      # the docs site
```

## Conventions

- Conventional commits (`feat: …`, `fix: …`).
- User-visible changes get an entry in the `CHANGELOG.md` of the package.
- README files and `docs/` are for users of the packages. How the repository is
  organized and works belongs here or in `.agents/`.
- A decision is one entry in the file of its area: the decision in bold, then
  why. Change an entry instead of adding a second one.
