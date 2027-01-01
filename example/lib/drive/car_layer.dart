import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:navigation_example/drive/car.dart';

/// Shows [car] as a small model on the map, also on 3D terrain.
///
/// The model is made of buildings, so the map draws it with the right
/// perspective and height.
class const CarLayer({
  required final Car car,
  required final CarControls controls,

  /// Notifies after each change of the car or the camera.
  required final Listenable changes,
  super.key,
}) extends StatefulWidget {
  @override
  State<CarLayer> createState() => _CarLayerState();
}

class _CarLayerState extends State<CarLayer> {
  static const _id = 'car';
  static const _color = 'color';
  static const _base = 'base';
  static const _top = 'top';

  StyleController? _style;
  bool _hasSource = false;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final style = StyleController.maybeOf(context);
    if (style == _style) return;
    _style = style;
    _hasSource = false;
    if (style != null) unawaited(_addTo(style));
  }

  @override
  void didUpdateWidget(CarLayer old) {
    super.didUpdateWidget(old);
    if (widget.changes == old.changes) return;
    old.changes.removeListener(_update);
    widget.changes.addListener(_update);
  }

  @override
  void dispose() {
    widget.changes.removeListener(_update);
    super.dispose();
  }

  Future<void> _addTo(StyleController style) async {
    await style.sources.add(
      GeoJsonSource.data(
        id: _id,
        data: _createData(),
        // Shows a change in the same frame as the camera.
        synchronousTiling: true,
      ),
    );
    if (!mounted || style != _style) return;
    _hasSource = true;
    await style.layers.add(
      FillExtrusionStyleLayer(
        id: _id,
        sourceId: _id,
        color: Expression.get(_color).convertToColor(),
        base: Expression.get(_base).asNumber(),
        height: Expression.get(_top).asNumber(),
      ),
    );
  }

  void _update() {
    if (!_hasSource) return;
    unawaited(_style?.sources.updateGeoJsonData(_id, _createData()));
  }

  GeoJsonData _createData() {
    final Car(:position, :heading, :speed) = widget.car;
    const metersPerLat = 111195.0;
    final metersPerLon = metersPerLat * cos(position.lat * pi / 180);
    final zoom = MapController.maybeOf(context)?.getCamera().zoom ?? 17;
    final metersPerPixel =
        2 * pi * 6378137 * cos(position.lat * pi / 180) / (512 * pow(2, zoom));
    // At least as long as an icon. The real size is too small for most zooms.
    final scale = max(1, 52 * metersPerPixel / _length);
    final (sinHeading, cosHeading) = (
      sin(heading * pi / 180),
      cos(heading * pi / 180),
    );
    Feature<Polygon> block(_Block block) {
      // The front wheels turn around their middle.
      final angle = block.steers
          ? widget.controls.steering * 30 * pi / 180
          : 0.0;
      Geographic corner(double side, double end) {
        final (dx, dy) = (
          side * block.width / 2,
          end * block.length / 2,
        );
        final x = (block.x + dx * cos(angle) + dy * sin(angle)) * scale;
        final y = (block.y - dx * sin(angle) + dy * cos(angle)) * scale;
        return Geographic(
          lon: position.lon + (x * cosHeading + y * sinHeading) / metersPerLon,
          lat: position.lat + (y * cosHeading - x * sinHeading) / metersPerLat,
        );
      }

      return Feature(
        geometry: Polygon.from([
          [
            corner(-1, -1),
            corner(1, -1),
            corner(1, 1),
            corner(-1, 1),
            corner(-1, -1),
          ],
        ]),
        properties: {
          _color: block.isBrakeLight && widget.controls.isBrakePressed
              ? '#ff2a1a'
              : block.color,
          _base: block.base * scale,
          _top: block.top * scale,
        },
      );
    }

    return .featureCollection(
      FeatureCollection([for (final part in _blocks) block(part)]),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

const _length = 4.4;
const _paint = '#e5342b';
const _glass = '#27333d';
const _tire = '#1b1b1d';

/// The parts of the car, in meters from its middle.
final List<_Block> _blocks = [
  for (final (x, y) in [(-0.8, 1.35), (0.8, 1.35), (-0.8, -1.35), (0.8, -1.35)])
    _Block(
      x: x,
      y: y,
      width: 0.3,
      length: 0.75,
      base: 0,
      top: 0.7,
      color: _tire,
      steers: y > 0,
    ),
  const _Block(
    width: 1.75,
    length: _length,
    base: 0.3,
    top: 0.85,
    color: _paint,
  ),
  const _Block(
    y: -0.25,
    width: 1.5,
    length: 2.3,
    base: 0.85,
    top: 1.3,
    color: _glass,
  ),
  const _Block(
    y: -0.35,
    width: 1.45,
    length: 1.7,
    base: 1.3,
    top: 1.42,
    color: _paint,
  ),
  for (final x in [-0.6, 0.6]) ...[
    _Block(
      x: x,
      y: 2.15,
      width: 0.4,
      length: 0.2,
      base: 0.5,
      top: 0.9,
      color: '#fff6cf',
    ),
    _Block(
      x: x,
      y: -2.15,
      width: 0.4,
      length: 0.2,
      base: 0.5,
      top: 0.92,
      color: '#7d1410',
      isBrakeLight: true,
    ),
  ],
];

/// A part of the car, from [base] to [top] meters above the ground.
class const _Block({
  required final double width,
  required final double length,
  required final double base,
  required final double top,
  required final String color,
  final double x = 0,
  final double y = 0,
  final bool steers = false,
  final bool isBrakeLight = false,
});
