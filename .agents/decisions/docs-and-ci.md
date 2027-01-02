# Docs site, demo and CI

- **The docs site is built with [Zensical](https://zensical.org)** from `docs/`
  and `zensical.toml`.
- **The docs are sorted by what an app developer does**: get started, get the data, navigate,
  design. `docs/services/index.md` is the one place that says which service has which data.
- **`docs.yml` publishes the site and the demo together**, as GitHub Pages has one
  deployment per repository: the site at `/flutter-navigation/`, and the example
  app at `/flutter-navigation/demo/`. The site links to the demo without the host,
  as it has another one in a preview.
- **Pull requests get a preview of both on Cloudflare Pages**, at
  `pr-<N>.flutter-navigation.pages.dev`. `docs.yml` builds it, and `preview.yml`
  publishes it from `main`, so that pull requests of forks get one without access to
  the Cloudflare token. The comments in `preview.yml` say how it treats their files.
  It needs the Cloudflare Pages project `flutter-navigation`, and the secrets
  `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN` in the environment
  `cloudflare-pages`.
- **Codecov gets the coverage of the unit tests and of the test on a map**, with a flag
  for each, as the map code only runs in the second. It never fails a pull request.
  It needs the secret `CODECOV_TOKEN`.
- **The API docs on pub.dev are grouped by topic.** Each public declaration has a
  `{@category …}` from the `dartdoc_options.yaml` of its package. The pages in `doc/`
  only link to the docs site, so that it stays the one place that explains things.
- **The icon is the arrow of the user on the green of the instructions**, in
  `docs/images/icon.svg`. The icons of the example app are made from it.
- **The screenshots are taken of a web build in Chromium at twice the size**, of the example
  app or of a page with a single widget, and saved as WebP:
    - Phones have 390 x 780 and `wide` has 1200 x 780 logical pixels, so that they have the
      same height next to each other. Single widgets are 420 wide, on `#E9EEF2`.
    - All show the example route in San Francisco with American units. `dark` is in German.
      `traffic` has the simulated traffic of the example app, so it doesn't belong next to a
      real traffic service.
    - pub.dev shows one of 620 x 620, as `doc/screenshot.webp` in each package. Two copies are
      needed, as a package only contains its own files.
- **Screenshots have no copyright notice below them**, as they only show what the
  packages do.
- **The demo is a WebAssembly build** without the headers for threads, which GitHub
  Pages can't send. Flutter then renders on one thread.
- **CI checks with the minimum and the latest stable Flutter**, and runs the
  integration test on a real map on Linux, which needs no emulator.
- **Each package and the example have their own `analysis_options.yaml` with
  `very_good_analysis`**, which also sets the format. pub.dev formats with the file of the
  package, and can't see one at the root of the repository, which cost 10 points.
- **CI checks the format with the latest stable Flutter**, as pub.dev does.
- **CI builds the example for Android and iOS**, as no test runs there.
