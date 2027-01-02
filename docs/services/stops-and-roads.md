# Stops and roads

Further requests to OSRM and Valhalla, for the time before and after a trip. The
[list of addresses](index.md#addresses) has those of both services.

## Best order of stops

`OsrmStopOrderService` and `ValhallaStopOrderService` find the fastest order of many stops.
The first and the last point stay where they are. Use the same place for both for a round
trip. From 10 points on, OSRM only estimates the best order.

```dart
final service = OsrmStopOrderService(
  url: Uri.parse('https://example.com/trip/v1/driving'),
);

final OrderedRoute(:route, :order) = await service.requestBestOrder(points);
final sorted = [for (final index in order) points[index]];
```

`route` is ready to start. During a trip, pass the sorted points without the first one to
[`changeWaypoints`](../navigation/controller.md#stops).

## Nearest road

`OsrmNearestRoadService` and `ValhallaNearestRoadService` find the road next to a place, for
example to put a point on it that the user tapped:

```dart
final service = ValhallaNearestRoadService(
  url: Uri.parse('https://example.com/locate'),
  costing: 'auto',
);

final road = await service.findNearestRoad(position);
if (road != null && road.distance < 50) {
  print('${road.name} at ${road.position}');
}
```

OSRM returns a road at any distance, so
check it.

## Roads of a recorded trip

`OsrmTrackMatchingService` and `ValhallaTrackMatchingService` find the roads that a track of
the GPS followed, such as a [recording](../testing.md#record-a-trip):

```dart
final service = ValhallaTrackMatchingService(
  url: Uri.parse('https://example.com/trace_route'),
  costing: 'auto',
);

final routes = await service.matchTrack(recording.locations);
```

There are several routes if the track has gaps, and none if it follows no roads. A route can
be started like any other, to drive the same way again.

The service sends one location every 30 m, and a long track in parts of `maxLocations`, one
request after the other. The public server of OSRM only takes about 10 at once. A larger
`spacing` needs fewer requests, but then the service can miss roads, or an end of the track.
Compare the length of the routes with the trip.
