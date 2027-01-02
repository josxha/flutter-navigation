# A real trip

GPS, voice and the background need plugins with native code, so they are up to your app. The
[example app](https://github.com/josxha/flutter-navigation/tree/main/example) does the first two.

## Locations

Pass a stream of `DeviceLocation` to the controller instead of a simulated drive. For example, with
[geolocator](https://pub.dev/packages/geolocator):

```dart
final locations = Geolocator.getPositionStream(
  locationSettings: const LocationSettings(accuracy: .bestForNavigation),
).map(
  (position) => DeviceLocation(
    position: GeoPoint(lat: position.latitude, lon: position.longitude),
    accuracy: position.accuracy,
    time: position.timestamp,
    // Platforms report 0 or -1 if they don't know the course.
    course: position.speed > 0 && position.heading >= 0 ? position.heading : null,
    speed: position.speed >= 0 ? position.speed : null,
  ),
);

controller.start(NavigationSession(route), locations);
```

Ask for the permission first, as in the documentation of `geolocator`.

## Voice

The controller tells what to say and when. Let a text-to-speech engine speak it, such as
[flutter_tts](https://pub.dev/packages/flutter_tts):

```dart
final tts = FlutterTts();
await tts.setLanguage('en-US');

final controller = NavigationController(
  requestRoute: routing.reroute,
  onSpokenInstruction: (instruction) => tts.speak(instruction.text),
);
```

Use the same language as for the [routing service](../services/routes.md), which sends the texts.
OSRM has [none](../services/index.md#routing-services).

## Background

The packages don't keep the app alive while the screen is off. Use a plugin for background
locations, or keep the screen on during the trip.

## Checklist

- Use a [server](../services/index.md#routing-services) that is made for your number of users, with
  a [backup](../services/offline.md#backup-servers).
- Check what happens [without a connection](../services/offline.md#without-a-connection).
- Show the attribution of the map and the routes, such as for OpenStreetMap.
- [Simulate](../testing.md) wrong turns before you drive.
