import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/src/following_zoom.dart';

void main() {
  test('zooms in while the maneuver comes closer', () {
    double at(double distance, {double zoom = 17, double minZoom = 15}) =>
        followingZoom(distance, zoom: zoom, minZoom: minZoom);

    expect(at(0), 17);
    expect(at(150), 17);
    expect(at(300), closeTo(16, 1e-9));
    expect(at(5000), 15);
    expect(at(300, zoom: 16), 16);
    expect(at(5000, zoom: 14), 14);
    expect(at(5000, minZoom: 17), 17);
  });
}
