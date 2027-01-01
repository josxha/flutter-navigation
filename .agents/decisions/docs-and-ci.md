# Docs site, demo and CI

- **The docs site is built with [Zensical](https://zensical.org)** from `docs/`
  and `zensical.toml`.
- **`docs.yml` publishes the site and the demo together**, as GitHub Pages has one
  deployment per repository: the site at `/flutter-navigation/`, and the example
  app at `/flutter-navigation/demo/`. Pull requests only build both.
- **The demo is a WebAssembly build** without the headers for threads, which GitHub
  Pages can't send. Flutter then renders on one thread.
- **CI checks with the minimum and the latest stable Flutter.**
