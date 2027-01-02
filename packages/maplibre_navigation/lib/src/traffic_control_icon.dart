import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:navigation_engine/navigation_engine.dart';

/// How many pixels of the image one logical pixel has.
const trafficControlPixelRatio = 3.0;

const _size = 32.0;
const _white = Color(0xFFFFFFFF);
const _red = Color(0xFFD0021B);

/// Draws the icon for [type] as a PNG.
Future<Uint8List> drawTrafficControl(TrafficControlType type) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(trafficControlPixelRatio);
  switch (type) {
    case .trafficLight:
      _drawTrafficLight(canvas);
    case .stop:
      _drawStop(canvas);
    case .giveWay:
      _drawGiveWay(canvas);
    case .railwayCrossing:
      _drawRailwayCrossing(canvas);
    case .tollBooth:
      _drawTollBooth(canvas);
  }
  final picture = recorder.endRecording();
  final pixels = (_size * trafficControlPixelRatio).round();
  final image = await picture.toImage(pixels, pixels);
  picture.dispose();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

void _drawTrafficLight(Canvas canvas) {
  final box = RRect.fromLTRBR(9, 2, 23, 30, const .circular(5));
  canvas
    ..drawRRect(box, Paint()..color = _white)
    ..drawRRect(box.deflate(1.5), Paint()..color = const Color(0xFF20262C));
  for (final (i, color) in const [
    Color(0xFFFF4B3E),
    Color(0xFFFFC22E),
    Color(0xFF35C759),
  ].indexed) {
    canvas.drawCircle(Offset(16, 8.5 + 7.5 * i), 2.8, Paint()..color = color);
  }
}

/// A regular polygon around the middle, with the first corner at [turn].
Path _polygon(int corners, double radius, {double turn = 0}) =>
    Path()..addPolygon([
      for (var i = 0; i < corners; i++)
        const Offset(16, 16) +
            Offset.fromDirection(turn + 2 * pi * i / corners, radius),
    ], true);

void _drawStop(Canvas canvas) {
  canvas
    ..drawPath(_polygon(8, 15, turn: pi / 8), Paint()..color = _white)
    ..drawPath(_polygon(8, 13.2, turn: pi / 8), Paint()..color = _red);
  // The sign has this text in most countries.
  final text = TextPainter(
    text: const TextSpan(
      text: 'STOP',
      style: TextStyle(color: _white, fontSize: 8.5, fontWeight: .w800),
    ),
    textDirection: .ltr,
  )..layout();
  text
    ..paint(canvas, Offset(16 - text.width / 2, 16 - text.height / 2))
    ..dispose();
}

void _drawGiveWay(Canvas canvas) {
  Paint line(Color color, double width) => Paint()
    ..color = color
    ..style = .stroke
    ..strokeJoin = .round
    ..strokeWidth = width;
  // It stands on a corner.
  final triangle = Path()
    ..addPolygon(const [Offset(4, 6), Offset(28, 6), Offset(16, 27)], true);
  canvas
    ..drawPath(triangle, line(_white, 7))
    ..drawPath(triangle, Paint()..color = _white)
    ..drawPath(triangle, line(_red, 4));
}

void _drawRailwayCrossing(Canvas canvas) {
  for (final (color, width) in const [(_red, 9.0), (_white, 5.0)]) {
    final line = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = .square;
    canvas
      ..drawLine(const Offset(7, 9), const Offset(25, 23), line)
      ..drawLine(const Offset(25, 9), const Offset(7, 23), line);
  }
}

/// A barrier, as the symbol for the currency differs.
void _drawTollBooth(Canvas canvas) {
  final sign = RRect.fromLTRBR(3, 3, 29, 29, const .circular(6));
  final bar = RRect.fromLTRBR(7, 11, 26, 16, const .circular(1.5));
  canvas
    ..drawRRect(sign, Paint()..color = _white)
    ..drawRRect(sign.deflate(1.5), Paint()..color = const Color(0xFF1F5FBF))
    ..drawRect(const .fromLTRB(8, 10, 12, 25), Paint()..color = _white)
    ..drawRRect(bar, Paint()..color = _white);
  for (final left in const [13.0, 19.0]) {
    canvas.drawRect(.fromLTWH(left, 11, 3, 5), Paint()..color = _red);
  }
}
