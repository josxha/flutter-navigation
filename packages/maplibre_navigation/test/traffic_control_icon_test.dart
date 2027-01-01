import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:maplibre_navigation/src/traffic_control_icon.dart';

void main() {
  testWidgets('draws an icon for each traffic control', (tester) async {
    await tester.runAsync(() async {
      for (final type in TrafficControlType.values) {
        final bytes = await drawTrafficControl(type);
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        expect(image.width, 32 * trafficControlPixelRatio);
        final pixels = (await image.toByteData())!;
        // The corners are free, and the middle isn't.
        expect(pixels.getUint8(3), 0);
        expect(
          pixels.getUint8((image.width * 48 + 48) * 4 + 3),
          255,
          reason: '$type',
        );
        image.dispose();
        codec.dispose();
      }
    });
  });
}
