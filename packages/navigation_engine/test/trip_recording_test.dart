import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_engine/navigation_engine.dart';

import 'routes.dart';

void main() {
  testWidgets('plays a trip again', (tester) async {
    final recording = TripRecording();
    final sent = [
      location(at(0, 0), speed: 10, course: 5),
      location(at(0, 10), seconds: 1),
      location(at(0, 40), seconds: 4),
    ];
    final received = await recording.record(Stream.fromIterable(sent)).toList();
    expect(received, sent);
    expect(recording.locations, sent);

    final copy = TripRecording.fromJson(
      jsonDecode(jsonEncode(recording.toJson())) as Map<String, Object?>,
    );
    final played = <DeviceLocation>[];
    var isDone = false;
    copy.play(speedFactor: 2).listen(played.add, onDone: () => isDone = true);
    await tester.pump();
    expect(played, hasLength(1));
    expect(played.single.position, at(0, 0));
    expect((played.single.speed, played.single.course), (10, 5));
    await tester.pump(const Duration(milliseconds: 500));
    expect(played, hasLength(2));
    await tester.pump(const Duration(milliseconds: 1400));
    expect(played, hasLength(2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(played, hasLength(3));
    expect(
      played.last.time.difference(played.first.time),
      const Duration(seconds: 2),
    );
    await tester.pump();
    await tester.pump();
    expect(isDone, isTrue);
  });

  test('can be empty', () async {
    expect(await TripRecording().play().toList(), isEmpty);
    expect(() => TripRecording().play(speedFactor: 0), throwsArgumentError);
  });
}
