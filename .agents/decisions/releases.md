# Releases

- **Both packages have the same version, and are released together**, with one tag such as
  `v0.1.0-dev.1`. They change together, and `maplibre_navigation` exports the engine.
- **`publish.yml` publishes them for the tag**, the engine first, and then creates the GitHub
  release from both changelogs. A version with a `-` is a pre-release.
- **The first version of a package is published by hand**, as pub.dev only allows the
  automated publishing for a package that exists. The workflow skips versions that are on
  pub.dev already.
- **The README files of the packages link to screenshots of a fixed commit**, as pub.dev keeps
  the README of each version. Change the commit when the screenshots change.

## A release

1. Set the version in the `pubspec.yaml` of both packages, for the engine also in the
   dependencies of `maplibre_navigation`, and in `docs/get-started/first-navigation.md`. Name
   the section in both `CHANGELOG.md` files after it.
2. Check both packages with `dart pub publish --dry-run`, and merge.
3. Push the tag from `main`.

Before the first tag, run `dart pub publish` in `packages/navigation_engine`, then in
`packages/maplibre_navigation`. Then enable the automated publishing from GitHub Actions on
pub.dev for both, with this repository and the tag pattern `v{{version}}`.
