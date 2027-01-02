# Example app

[![GitHub stars](https://img.shields.io/github/stars/josxha/flutter-navigation?style=flat&logo=github)](https://github.com/josxha/flutter-navigation)

Plans a route and navigates along it. Before the start, choose:

- an example route, or your own start and destination. The start can be your
  location. Add stops on the way if you like.
- car, bicycle or walking
- a simulation with its speed, a car that you drive yourself with a joystick and
  pedals or the arrow keys, or GPS
- no traffic, simulated traffic, or the one on the autobahns in Germany
- the map: VersaTiles Colorful or Dark, OpenFreeMap Liberty, or the imagery of
  Mapterhorn on 3D terrain
- the routing service: Valhalla or OSRM
- the language of the app and the voice. By default, it is the one of your device.

Tap one of the other routes on the map to take that one. On the way, edit the stops of
the route. In a simulation, a debug menu lets the driver miss a turn or leave the route,
and turns off the GPS.

[Try it in your browser](https://josxha.github.io/flutter-navigation/demo/), or run
`flutter run` in this folder.

## Routing servers

The app uses the public Valhalla and OSRM servers of FOSSGIS, which volunteers run
for light use. Their
[terms of use](https://www.fossgis.de/arbeitsgruppen/osm-server/nutzungsbedingungen/)
allow an average of 10 requests per minute over all users of an app, and commercial
use only where routing is not an essential part of it. Use your own server or a paid
service in an app for navigation.

The routes are made from
[OpenStreetMap](https://www.openstreetmap.org/copyright) data (ODbL).
