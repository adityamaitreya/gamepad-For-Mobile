import 'package:material_ui/material_ui.dart';

import 'pad_layout.dart';
import 'pad_state.dart';

const _surface = Color(0xFF1C2027);
const _outline = Color(0xFF39404D);
const _pressed = Color(0xFF4F8CFF);
const _label = Color(0xFFDDE3EE);

/// Builds one control. The pad and the layout editor both use this, so the
/// editor shows exactly what will be played with.
Widget padControl(
  PadControl control, {
  required void Function(PadButton button, bool pressed) onButton,
  required void Function(PadControl trigger, double value) onTrigger,
  required void Function(PadControl stick, Offset value) onStick,
  required ValueChanged<int> onHat,
}) {
  Widget button(PadButton button, [IconData? icon]) => HoldButton(
    label: control.label,
    icon: icon,
    radius: icon == null ? 14 : 40,
    onChanged: (pressed) => onButton(button, pressed),
  );
  return switch (control) {
    PadControl.lt || PadControl.rt => Trigger(
      label: control.label,
      onChanged: (value) => onTrigger(control, value),
    ),
    PadControl.leftStick || PadControl.rightStick => Stick(
      label: control.label,
      onChanged: (value) => onStick(control, value),
    ),
    PadControl.dpad => DPad(onChanged: onHat),
    PadControl.face => FaceButtons(onChanged: onButton),
    PadControl.lb => button(PadButton.lb),
    PadControl.rb => button(PadButton.rb),
    PadControl.l3 => button(PadButton.l3),
    PadControl.r3 => button(PadButton.r3),
    PadControl.select => button(PadButton.select, Icons.filter_none),
    PadControl.guide => button(PadButton.guide, Icons.sports_esports),
    PadControl.start => button(PadButton.start, Icons.menu),
  };
}

/// Every control uses raw pointer events rather than gestures: they arrive
/// without the delay of gesture recognition, and any number of fingers can be
/// down at the same time.
class HoldButton extends StatefulWidget {
  const HoldButton({
    super.key,
    required this.label,
    required this.onChanged,
    this.icon,
    this.radius = 14,
  });

  final String label;
  final IconData? icon;
  final double radius;
  final ValueChanged<bool> onChanged;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  final Set<int> _pointers = {};

  void _update(VoidCallback change) {
    final before = _pointers.isNotEmpty;
    change();
    final after = _pointers.isNotEmpty;
    if (before == after) return;
    widget.onChanged(after);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _update(() => _pointers.add(e.pointer)),
      onPointerUp: (e) => _update(() => _pointers.remove(e.pointer)),
      onPointerCancel: (e) => _update(() => _pointers.remove(e.pointer)),
      child: Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _pointers.isNotEmpty ? _pressed : _surface,
            border: Border.all(color: _outline, width: 1.5),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
          child: Center(
            child: widget.icon != null
                ? Icon(widget.icon, color: _label, size: 20)
                : Text(
                    widget.label,
                    style: const TextStyle(
                      color: _label,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Analog trigger. See [triggerFromSlide] for how sliding maps to pressure.
class Trigger extends StatefulWidget {
  const Trigger({super.key, required this.label, required this.onChanged});

  final String label;
  final ValueChanged<double> onChanged;

  @override
  State<Trigger> createState() => _TriggerState();
}

class _TriggerState extends State<Trigger> {
  int? _pointer;
  double _startY = 0;
  double _value = 0;

  void _set(double value) {
    if (value == _value) return;
    widget.onChanged(value);
    setState(() => _value = value);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;

        void track(PointerEvent e) {
          if (e.pointer == _pointer) {
            _set(triggerFromSlide(e.localPosition.dy - _startY, height));
          }
        }

        void release(PointerEvent e) {
          if (e.pointer != _pointer) return;
          _pointer = null;
          _set(0);
        }

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (_pointer != null) return;
            _pointer = e.pointer;
            _startY = e.localPosition.dy;
            track(e);
          },
          onPointerMove: track,
          onPointerUp: release,
          onPointerCancel: release,
          child: Semantics(
            button: true,
            label: widget.label,
            excludeSemantics: true,
            // Fills from the top, the way the finger slides.
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: const [_pressed, _surface],
                  stops: [_value, _value],
                ),
                border: Border.all(color: _outline, width: 1.5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Text(
                  widget.label,
                  style: const TextStyle(
                    color: _label,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Analog stick. Follows one finger and springs back when it lifts.
class Stick extends StatefulWidget {
  const Stick({super.key, required this.label, required this.onChanged});

  final String label;
  final ValueChanged<Offset> onChanged;

  @override
  State<Stick> createState() => _StickState();
}

class _StickState extends State<Stick> {
  int? _pointer;
  Offset _value = Offset.zero;

  void _set(Offset value) {
    if (value == _value) return;
    widget.onChanged(value);
    setState(() => _value = value);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final center = size.center(Offset.zero);
        // The knob reaches full travel before the finger leaves the base.
        final travel = size.shortestSide / 2 * 0.7;

        void track(PointerEvent e) {
          if (e.pointer == _pointer) {
            _set(stickFromTouch(e.localPosition - center, travel));
          }
        }

        void release(PointerEvent e) {
          if (e.pointer != _pointer) return;
          _pointer = null;
          _set(Offset.zero);
        }

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            _pointer ??= e.pointer;
            track(e);
          },
          onPointerMove: track,
          onPointerUp: release,
          onPointerCancel: release,
          child: Semantics(
            label: widget.label,
            child: CustomPaint(
              size: size,
              painter: _StickPainter(_value, travel, _pointer != null),
            ),
          ),
        );
      },
    );
  }
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.value, this.travel, this.active);

  final Offset value;
  final double travel;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas
      ..drawCircle(center, radius, Paint()..color = _surface)
      ..drawCircle(
        center,
        radius - 1,
        Paint()
          ..color = _outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      )
      ..drawCircle(
        center + value * travel,
        radius * 0.45,
        Paint()..color = active ? _pressed : _outline,
      );
  }

  @override
  bool shouldRepaint(_StickPainter old) =>
      old.value != value || old.travel != travel || old.active != active;
}

/// Eight-way D-pad. The thumb can roll between directions without lifting.
class DPad extends StatefulWidget {
  const DPad({super.key, required this.onChanged});

  final ValueChanged<int> onChanged;

  @override
  State<DPad> createState() => _DPadState();
}

class _DPadState extends State<DPad> {
  int? _pointer;
  int _hat = PadState.hatNeutral;

  void _set(int hat) {
    if (hat == _hat) return;
    widget.onChanged(hat);
    setState(() => _hat = hat);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final center = size.center(Offset.zero);

        void track(PointerEvent e) {
          if (e.pointer == _pointer) {
            _set(hatFromTouch(e.localPosition - center, size.shortestSide / 2));
          }
        }

        void release(PointerEvent e) {
          if (e.pointer != _pointer) return;
          _pointer = null;
          _set(PadState.hatNeutral);
        }

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            _pointer ??= e.pointer;
            track(e);
          },
          onPointerMove: track,
          onPointerUp: release,
          onPointerCancel: release,
          child: Semantics(
            label: 'D-pad',
            child: CustomPaint(size: size, painter: _DPadPainter(_hat)),
          ),
        );
      },
    );
  }
}

class _DPadPainter extends CustomPainter {
  _DPadPainter(this.hat);

  final int hat;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final reach = size.shortestSide / 2;
    final arm = reach * 0.36;

    // Up, right, down, left. A diagonal lights both of its neighbours.
    for (var i = 0; i < 4; i++) {
      final direction = i * 2;
      final distance = (hat - direction + 8) % 8;
      final lit =
          hat != PadState.hatNeutral && (distance <= 1 || distance == 7);
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(direction * 0.7853981633974483);
      final shape = RRect.fromLTRBR(
        -arm,
        -reach,
        arm,
        -arm * 0.55,
        Radius.circular(arm * 0.35),
      );
      canvas
        ..drawRRect(shape, Paint()..color = lit ? _pressed : _surface)
        ..drawRRect(
          shape,
          Paint()
            ..color = _outline
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_DPadPainter old) => old.hat != hat;
}

/// The A, B, X, Y diamond. A thumb can slide from one button to the next, and
/// two thumbs can hold two buttons.
class FaceButtons extends StatefulWidget {
  const FaceButtons({super.key, required this.onChanged});

  final void Function(PadButton button, bool pressed) onChanged;

  @override
  State<FaceButtons> createState() => _FaceButtonsState();
}

class _FaceButtonsState extends State<FaceButtons> {
  /// Same directions as the D-pad: 0 up, 2 right, 4 down, 6 left.
  static const _positions = {
    PadButton.y: Offset(0, -1),
    PadButton.b: Offset(1, 0),
    PadButton.a: Offset(0, 1),
    PadButton.x: Offset(-1, 0),
  };
  static const _colors = {
    PadButton.y: Color(0xFFF2C14E),
    PadButton.b: Color(0xFFE5534B),
    PadButton.a: Color(0xFF57B65F),
    PadButton.x: Color(0xFF4F8CFF),
  };

  final Map<int, PadButton?> _held = {};

  void _update(VoidCallback change) {
    final before = _held.values.nonNulls.toSet();
    change();
    final after = _held.values.nonNulls.toSet();
    final released = before.difference(after);
    final pressed = after.difference(before);
    if (released.isEmpty && pressed.isEmpty) return;
    for (final b in released) {
      widget.onChanged(b, false);
    }
    for (final b in pressed) {
      widget.onChanged(b, true);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final center = size.center(Offset.zero);
        final radius = size.shortestSide / 2;
        final buttonSize = radius * 0.78;
        final spread = radius - buttonSize / 2;

        PadButton? hit(Offset position) {
          final offset = position - center;
          if (offset.distance < radius * 0.15) return null;
          return _positions.entries
              .reduce(
                (a, b) =>
                    (a.value * spread - offset).distanceSquared <=
                        (b.value * spread - offset).distanceSquared
                    ? a
                    : b,
              )
              .key;
        }

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) =>
              _update(() => _held[e.pointer] = hit(e.localPosition)),
          onPointerMove: (e) =>
              _update(() => _held[e.pointer] = hit(e.localPosition)),
          onPointerUp: (e) => _update(() => _held.remove(e.pointer)),
          onPointerCancel: (e) => _update(() => _held.remove(e.pointer)),
          child: Stack(
            children: [
              for (final MapEntry(key: button, value: position)
                  in _positions.entries)
                Positioned.fromRect(
                  rect: Rect.fromCircle(
                    center: center + position * spread,
                    radius: buttonSize / 2,
                  ),
                  child: _FaceButton(
                    label: button.name.toUpperCase(),
                    color: _colors[button]!,
                    pressed: _held.containsValue(button),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _FaceButton extends StatelessWidget {
  const _FaceButton({
    required this.label,
    required this.color,
    required this.pressed,
  });

  final String label;
  final Color color;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: pressed ? color : _surface,
          border: Border.all(color: color, width: 2),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: pressed ? const Color(0xFF101216) : color,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
