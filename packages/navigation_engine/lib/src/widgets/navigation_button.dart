import 'package:flutter/widgets.dart';

/// The icon of a [NavigationButton].
///
/// {@category Widgets}
enum NavigationIcon {
  /// A cross.
  close(_paintClose),

  /// An arrow head, as the location of the user.
  follow(_paintFollow),

  /// A route between two points.
  overview(_paintOverview),

  /// A plus.
  zoomIn(_paintZoomIn),

  /// A minus.
  zoomOut(_paintZoomOut),

  /// A speaker with sound waves.
  sound(_paintSound),

  /// A speaker with a cross.
  muted(_paintMuted);

  const new(this._paint);

  /// Paints the icon in a square of 24 by 24.
  final void Function(Canvas canvas, Color color) _paint;
}

/// A round button of the navigation, without a design library.
///
/// {@category Widgets}
class const NavigationButton({
  /// The icon on the button.
  required final NavigationIcon icon,

  /// What the button does, for screen readers.
  required final String label,

  /// Called when the user taps the button.
  required final VoidCallback onPressed,

  /// The color behind the icon.
  required final Color backgroundColor,

  /// The color of the icon.
  required final Color color,

  super.key,

  /// Whether the button casts a shadow on what is below it.
  final bool elevated = true,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: onPressed,
    excludeSemantics: true,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => onPressed(),
        ),
      },
      child: GestureDetector(
        behavior: .opaque,
        onTap: onPressed,
        child: Container(
          width: 48,
          height: 48,
          padding: const .all(12),
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: .circle,
            boxShadow: [
              if (elevated)
                const BoxShadow(color: Color(0x33000000), blurRadius: 6),
            ],
          ),
          child: CustomPaint(painter: _IconPainter(icon, color)),
        ),
      ),
    ),
  );
}

class const _IconPainter(final NavigationIcon icon, final Color color)
    extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    icon._paint(canvas, color);
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      icon != old.icon || color != old.color;
}

Paint _stroke(Color color) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2.2
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _paintClose(Canvas canvas, Color color) {
  final paint = _stroke(color);
  canvas
    ..drawLine(const Offset(5, 5), const Offset(19, 19), paint)
    ..drawLine(const Offset(19, 5), const Offset(5, 19), paint);
}

void _paintFollow(Canvas canvas, Color color) => canvas.drawPath(
  Path()..addPolygon(const [
    Offset(12, 2),
    Offset(20, 21),
    Offset(12, 17),
    Offset(4, 21),
  ], true),
  Paint()..color = color,
);

void _paintOverview(Canvas canvas, Color color) {
  final paint = _stroke(color);
  canvas
    ..drawCircle(const Offset(5, 19), 2.5, paint)
    ..drawCircle(const Offset(19, 5), 2.5, paint)
    ..drawPath(
      Path()
        ..moveTo(7.5, 19)
        ..lineTo(15, 19)
        ..arcToPoint(
          const Offset(15, 12),
          radius: const Radius.circular(3.5),
          clockwise: false,
        )
        ..lineTo(9, 12)
        ..arcToPoint(const Offset(9, 5), radius: const Radius.circular(3.5))
        ..lineTo(16.5, 5),
      paint,
    );
}

void _paintZoomIn(Canvas canvas, Color color) {
  _paintZoomOut(canvas, color);
  canvas.drawLine(const Offset(12, 5), const Offset(12, 19), _stroke(color));
}

void _paintZoomOut(Canvas canvas, Color color) =>
    canvas.drawLine(const Offset(5, 12), const Offset(19, 12), _stroke(color));

void _paintSound(Canvas canvas, Color color) {
  _paintSpeaker(canvas, color);
  final paint = _stroke(color);
  canvas
    ..drawArc(const Rect.fromLTWH(9, 8, 8, 8), -0.9, 1.8, false, paint)
    ..drawArc(const Rect.fromLTWH(5, 4, 16, 16), -0.9, 1.8, false, paint);
}

void _paintMuted(Canvas canvas, Color color) {
  _paintSpeaker(canvas, color);
  final paint = _stroke(color);
  canvas
    ..drawLine(const Offset(15, 9), const Offset(21, 15), paint)
    ..drawLine(const Offset(21, 9), const Offset(15, 15), paint);
}

void _paintSpeaker(Canvas canvas, Color color) => canvas.drawPath(
  Path()..addPolygon(const [
    Offset(2, 9),
    Offset(6, 9),
    Offset(11, 4),
    Offset(11, 20),
    Offset(6, 15),
    Offset(2, 15),
  ], true),
  Paint()..color = color,
);
