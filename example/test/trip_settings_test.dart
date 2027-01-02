import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/trip_options.dart';

void main() {
  const place = GeoPoint(lat: 37.78, lon: -122.45);

  test('a stop is between the start and the destination', () {
    const example = TripSettings();
    final settings = example.copyWith(nextPoint: .stop).withPoint(.stop, place);
    expect(
      [for (final point in settings.points!) point.position],
      [example.start, place, example.destination],
    );
    expect(settings.example, example.example);
    expect(settings.isBundled, isFalse);
    expect(settings.nextPoint, TripPoint.start);
    expect(settings.routeKey, isNot(example.routeKey));
    // Another speed needs no new route.
    expect(settings.copyWith(speed: 5).routeKey, settings.routeKey);

    expect(settings.withStops(const []).isBundled, isTrue);
    expect(settings.withPoint(.start, place).stops, isEmpty);
    expect(settings.withExample(.salzburg).stops, isEmpty);
  });
}
