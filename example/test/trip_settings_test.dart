import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/trip_options.dart';

void main() {
  const place = GeoPoint(lat: 37.78, lon: -122.45);

  test('a stop is between the start and the destination', () {
    const example = TripSettings();
    final settings = example.copyWith(isAddingStop: true).withTap(place);
    expect(
      [for (final point in settings.points!) point.position],
      [example.start, place, example.destination],
    );
    expect(settings.example, example.example);
    expect(settings.isBundled, isFalse);
    expect(settings.isAddingStop, isFalse);
    expect(settings.routeKey, isNot(example.routeKey));
    // Another speed needs no new route.
    expect(settings.copyWith(speed: 5).routeKey, settings.routeKey);

    expect(settings.withStops(const []).isBundled, isTrue);
    expect(settings.withPoint(.start, place).stops, isEmpty);
    expect(settings.withExample(.salzburg).stops, isEmpty);
  });

  test('a stop before the destination keeps what is next', () {
    final started = const TripSettings().withExample(null).withTap(place);
    final adding = started.copyWith(isAddingStop: true);
    for (final settings in [
      adding.withTap(const GeoPoint(lat: 37.77, lon: -122.44)),
      adding.copyWith(isAddingStop: false),
    ]) {
      expect(settings.nextPoint, TripPoint.destination);
      const end = GeoPoint(lat: 37.76, lon: -122.43);
      final done = settings.withTap(end);
      expect(done.start, place);
      expect(done.destination, end);
      expect(done.stops, settings.stops);
    }
  });
}
