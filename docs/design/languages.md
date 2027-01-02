# Languages and units

The instructions come from the routing service, which usually takes a language.
`NavigationLabels` has the other texts:

```dart
NavigationOverlay(
  controller: controller,
  labels: .forLocale(Localizations.localeOf(context)),
)
```

`forLocale` has German, English, Spanish, French, Italian, Dutch, Polish, and the
Portuguese of Portugal and Brazil. It also uses the units of the country, and its format
of numbers and times, such as `1,2 km` and `14:05` in Germany, and `0.7 mi` and
`2:05 PM` in the United States. On Android and iOS, the device sets the format of times.

Extend `NavigationLabels` for another language, or a translation such as
`GermanLabels` to change single texts:

```dart
class MyLabels extends GermanLabels {
  @override
  String get arrived => 'Da!';
}
```

`units` sets the units yourself:

| `units`          | Distances              | Speeds |
|------------------|------------------------|--------|
| `.metric`        | Meters, kilometers     | km/h   |
| `.imperial`      | Feet, miles            | mph    |
| `.imperialYards` | Yards, miles           | mph    |
| `.nautical`      | Meters, nautical miles | kn     |

`speedUnit` sets another unit for speeds, such as `.metersPerSecond`. Pass the same
`units` to the [routing service](../services/routes.md) for the voice. Most services only know
metric and imperial units, so they use the closest ones.
