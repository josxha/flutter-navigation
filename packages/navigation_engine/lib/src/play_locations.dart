import 'dart:async';

import 'package:navigation_engine/src/device_location.dart';

/// Sends the [locations] with the time between them, and the first one right
/// away.
Stream<DeviceLocation> playLocations(Iterable<DeviceLocation> locations) {
  final iterator = locations.iterator;
  final controller = StreamController<DeviceLocation>();
  Timer? timer;
  var hasNext = iterator.moveNext();

  void send() {
    if (!hasNext) {
      unawaited(controller.close());
      return;
    }
    final location = iterator.current;
    hasNext = iterator.moveNext();
    final wait = hasNext
        ? iterator.current.time.difference(location.time)
        : Duration.zero;
    timer = Timer(wait, send);
    controller.add(location);
  }

  controller
    ..onListen = send
    ..onPause = (() => timer?.cancel())
    ..onResume = send
    ..onCancel = () => timer?.cancel();
  return controller.stream;
}
