# Errors and offline

What happens if a service or the connection fails.

## Errors

| Exception             | When                                                     |
|-----------------------|----------------------------------------------------------|
| `RoutingException`    | The service returned an error or a broken response. `isNoRoute` is true if there is no way between the points |
| `TimeoutException`    | No answer within `timeout`, 20 seconds by default        |
| `ClientException`     | No connection. It is from `package:http`                 |

## Backup servers

`BackupRoutingService` asks the next service if one fails:

```dart
final routing = BackupRoutingService([
  ValhallaService(url: url, costing: 'auto', timeout: const Duration(seconds: 10)),
  MapTilerService(key: 'YOUR_KEY'),
]);

NavigationController(requestRoute: routing.reroute)
```

The services can be different ones. A service that failed comes last for a minute, which
`pause` changes. Keep the object during a trip, as it remembers that.

Use short timeouts. The controller gives up a request after 30 seconds in total, and a
service waits 20 seconds by default.

If a service finds no route, that is the answer, and the others are not asked. If all fail,
you get the first error.

## Without a connection

A trip needs no connection if you load everything before it: the routes with their
alternatives, the [traffic lights](road-data.md#traffic-lights-and-signs) and the
[elevations](road-data.md#elevations). How you keep them is up to you, as they are plain Dart objects.
Or keep the responses of the services. Pass the data back to start:

```dart
controller.start(
  NavigationSession(
    route.copyWith(trafficControls: trafficLights),
  ),
  locations,
  alternatives: alternatives,
);
```

If the user leaves the route, the trip goes on once they are back on it, or if they take
one of the alternatives. Without a connection, `requestRoute` can return an empty list to
keep the route.

For the map, download the area around the route with the
[OfflineManager](https://maplibre.org/flutter-maplibre/docs/offline/) of `maplibre`, which is
not on web.
