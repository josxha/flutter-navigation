import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_navigation/src/conversions.dart';
import 'package:maplibre_navigation/src/user_motion.dart';

/// Shows [user] on the map as an arrow that lies on it and points along the
/// road.
///
/// It doesn't use the `layers` of a [MapChild], because those show a change
/// some frames late. The camera would turn before the arrow does.
class const UserArrow({
  required final ValueListenable<UserPose?> user,

  /// The PNG of [drawArrow].
  required final Uint8List image,
  super.key,
}) extends StatefulWidget {
  static const _idPrefix = 'navigation-user-';

  /// Whether [layer] shows the arrow.
  static bool isLayer(StyleLayer layer) => layer.id.startsWith(_idPrefix);

  @override
  State<UserArrow> createState() => _UserArrowState();
}

class _UserArrowState extends State<UserArrow> {
  static const _course = 'course';
  static const _opacity = 'opacity';

  late final _id = '${UserArrow._idPrefix}${identityHashCode(this)}';
  StyleController? _style;

  /// Whether the source is in [_style].
  bool _hasSource = false;

  @override
  void initState() {
    super.initState();
    widget.user.addListener(_update);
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
  void didUpdateWidget(UserArrow old) {
    super.didUpdateWidget(old);
    if (widget.user != old.user) {
      old.user.removeListener(_update);
      widget.user.addListener(_update);
      _update();
    }
    if (widget.image != old.image) {
      if (_style case final style?) unawaited(_addImage(style));
    }
  }

  @override
  void dispose() {
    widget.user.removeListener(_update);
    if (_style case final style? when _hasSource) unawaited(_removeFrom(style));
    super.dispose();
  }

  Future<void> _addImage(StyleController style) =>
      style.addImage(_id, widget.image, pixelRatio: _arrowPixelRatio);

  Future<void> _addTo(StyleController style) async {
    bool isCurrent() => mounted && style == _style;
    await _addImage(style);
    if (!isCurrent()) return style.removeImage(_id);
    await style.sources.add(
      GeoJsonSource.data(
        id: _id,
        data: _data(widget.user.value),
        // Shows a change in the next frame, together with the camera.
        synchronousTiling: true,
      ),
    );
    if (!isCurrent()) return _removeFrom(style);
    _hasSource = true;
    _update();
    await style.layers.add(
      SymbolStyleLayer(
        id: _id,
        sourceId: _id,
        iconImage: .literal(_id),
        iconSize: const .literal(1.25),
        iconRotate: Expression.get(_course).asNumber(),
        iconOpacity: Expression.get(_opacity).asNumber(),
        iconRotationAlignment: const .literal(IconRotationAlignment.map),
        // The map turns an upright icon by the direction of east on the screen,
        // which is up to 12 degrees off at a pitch of 50.
        iconPitchAlignment: const .literal(IconPitchAlignment.map),
        iconAllowOverlap: const .literal(true),
        iconIgnorePlacement: const .literal(true),
      ),
    );
    if (!isCurrent()) await _removeFrom(style);
  }

  Future<void> _removeFrom(StyleController style) async {
    // All at once, before the map closes.
    await (
      style.layers.remove(_id),
      style.sources.remove(_id),
      style.removeImage(_id),
    ).wait;
  }

  void _update() {
    if (!_hasSource) return;
    unawaited(
      _style?.sources.updateGeoJsonData(_id, _data(widget.user.value)),
    );
  }

  static GeoJsonData _data(UserPose? user) => .featureCollection(
    FeatureCollection([
      if (user != null)
        Feature(
          geometry: Point(user.position.toGeographic()),
          properties: {
            _course: user.course ?? 0,
            // Faint while the place is only an estimate.
            _opacity: user.isEstimated ? 0.5 : 1,
          },
        ),
    ]),
  );

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

const _arrowPixelRatio = 3.0;

/// Draws the user as an arrow that points up, as a PNG.
Future<Uint8List> drawArrow(Color color) async {
  const size = 44.0;
  final recorder = ui.PictureRecorder();
  final arrow = Path()
    ..addPolygon(const [
      Offset(22, 5),
      Offset(37, 38),
      Offset(22, 31),
      Offset(7, 38),
    ], true);
  Canvas(recorder)
    ..scale(_arrowPixelRatio)
    ..drawShadow(arrow, const Color(0xFF000000), 2, false)
    ..drawPath(
      arrow,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeJoin = StrokeJoin.round,
    )
    ..drawPath(arrow, Paint()..color = color);
  final picture = recorder.endRecording();
  final pixels = (size * _arrowPixelRatio).round();
  final image = await picture.toImage(pixels, pixels);
  picture.dispose();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}
