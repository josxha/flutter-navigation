# Releases

- **Both packages have the same version, and are released together**, with one tag such as
  `v0.1.0-dev.1`. They change together, and `maplibre_navigation` exports the engine.
- **`publish.yml` publishes them for the tag**, the engine first. There is no GitHub release, as
  the changelogs are on pub.dev.
- **Nothing is published before the format, the analyzer, the tests and the dry run of both
  packages pass**, as a version on pub.dev can't be replaced. The tag has to be on `main`, where
  `ci.yml` runs the slow checks: the test on a map and the builds for phones.
- **A `-dev` version of `maplibre_navigation` only takes the engine of the same version**,
  such as `'>=0.1.0-dev.1 <0.1.0-dev.2'`. Any of them can break, and `^` would allow all
  versions below 0.2.0. pub.dev warns about an exact version, but not about this range.
- **The first version of a package is published by hand**, as pub.dev only allows the
  automated publishing for a package that exists. The workflow skips versions that are on
  pub.dev already.
- **The README files of the packages link to screenshots of a fixed commit**, as pub.dev keeps
  the README of each version. Change the commit when the screenshots change.

## A release

1. Set the version in the `pubspec.yaml` of both packages, for the engine also in the
   dependencies of `maplibre_navigation`, and in `docs/get-started/first-navigation.md`. Name
   the section in both `CHANGELOG.md` files after it. A version without a `-` gets one section
   with everything since the last such version, without those of the pre-releases between them.
2. Check both packages with `dart pub publish --dry-run`, and merge.
3. Push the tag from `main`, once `ci.yml` has passed there.

pub.dev only accepts that if the automated publishing from GitHub Actions is enabled for both
packages, with this repository and the tag pattern `v{{version}}`.
