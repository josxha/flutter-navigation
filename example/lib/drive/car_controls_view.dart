import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/app_texts.dart';
import 'package:navigation_example/drive/car.dart';

/// A joystick to steer, and the pedals of the car.
class const CarControlsView({
  required final CarControls controls,
  super.key,
}) extends StatelessWidget {
  /// With less space, everything gets smaller.
  static const double _minWidth = 300;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final row = _buildRow(AppTexts.of(context));
      return constraints.maxWidth >= _minWidth
          ? row
          : FittedBox(
              child: SizedBox(width: _minWidth, child: row),
            );
    },
  );

  Widget _buildRow(AppTexts texts) => Row(
    mainAxisAlignment: .spaceBetween,
    crossAxisAlignment: .end,
    textDirection: .ltr,
    children: [
      _Joystick(onChanged: (steering) => controls.steering = steering),
      Row(
        mainAxisSize: .min,
        crossAxisAlignment: .end,
        spacing: 12,
        children: [
          _Pedal(
            label: texts.brake,
            color: const Color(0xFFC62828),
            size: const Size(64, 72),
            onChanged: (isPressed) => controls.isBrakePressed = isPressed,
          ),
          _Pedal(
            label: texts.gas,
            color: const Color(0xFF2E7D32),
            size: const Size(64, 104),
            onChanged: (isPressed) => controls.isGasPressed = isPressed,
          ),
        ],
      ),
    ],
  );
}

class const _Joystick({
  /// Called with the side, from -1 for left to 1 for right.
  required final ValueChanged<double> onChanged,
}) extends StatefulWidget {
  @override
  State<_Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<_Joystick> {
  static const double _size = 124;
  static const double _knobSize = 52;
  static const double _reach = (_size - _knobSize) / 2;

  /// The first finger has the joystick until it leaves.
  int? _pointer;
  Offset _knob = .zero;

  void _move(PointerEvent event) {
    if (event.pointer != _pointer) return;
    var offset = event.localPosition - const Offset(_size / 2, _size / 2);
    if (offset.distance > _reach) offset *= _reach / offset.distance;
    setState(() => _knob = offset);
    widget.onChanged(offset.dx / _reach);
  }

  void _release(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    setState(() => _knob = .zero);
    widget.onChanged(0);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: AppTexts.of(context).joystick,
    child: Listener(
      behavior: .opaque,
      onPointerDown: (event) {
        _pointer ??= event.pointer;
        _move(event);
      },
      onPointerMove: _move,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: Container(
        width: _size,
        height: _size,
        decoration: const BoxDecoration(
          shape: .circle,
          color: Color(0x73000000),
        ),
        child: Stack(
          alignment: .center,
          children: [
            const Align(
              alignment: .centerLeft,
              child: Icon(Icons.chevron_left, color: Colors.white),
            ),
            const Align(
              alignment: .centerRight,
              child: Icon(Icons.chevron_right, color: Colors.white),
            ),
            Transform.translate(
              offset: _knob,
              child: Container(
                width: _knobSize,
                height: _knobSize,
                decoration: const BoxDecoration(
                  shape: .circle,
                  color: Colors.white,
                  boxShadow: [BoxShadow(blurRadius: 6, color: Colors.black38)],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class const _Pedal({
  required final String label,
  required final Color color,
  required final Size size,
  required final ValueChanged<bool> onChanged,
}) extends StatefulWidget {
  @override
  State<_Pedal> createState() => _PedalState();
}

class _PedalState extends State<_Pedal> {
  final _pointers = <int>{};

  void _change(VoidCallback change) {
    setState(change);
    widget.onChanged(_pointers.isNotEmpty);
  }

  void _release(PointerEvent event) =>
      _change(() => _pointers.remove(event.pointer));

  @override
  Widget build(BuildContext context) {
    final isPressed = _pointers.isNotEmpty;
    return Semantics(
      button: true,
      child: Listener(
        behavior: .opaque,
        onPointerDown: (event) => _change(() => _pointers.add(event.pointer)),
        onPointerUp: _release,
        onPointerCancel: _release,
        child: Container(
          width: widget.size.width,
          height: widget.size.height,
          alignment: .center,
          padding: const .symmetric(horizontal: 4),
          transform: isPressed
              ? Matrix4.translationValues(0, 3, 0)
              : Matrix4.identity(),
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: isPressed ? 1 : 0.8),
            borderRadius: .circular(16),
            border: Border.all(color: Colors.white, width: 2),
          ),
          // The pedals are as wide in every language.
          child: FittedBox(
            fit: .scaleDown,
            child: Text(
              widget.label,
              style: const TextStyle(color: Colors.white, fontWeight: .w600),
            ),
          ),
        ),
      ),
    );
  }
}
