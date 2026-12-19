import 'package:material_ui/material_ui.dart';

import 'controls.dart';
import 'pad_layout.dart';

/// Lets the player drag controls around and resize them.
class EditLayoutScreen extends StatefulWidget {
  const EditLayoutScreen({
    super.key,
    required this.initial,
    required this.onSave,
  });

  final PadLayout initial;
  final ValueChanged<PadLayout> onSave;

  @override
  State<EditLayoutScreen> createState() => _EditLayoutScreenState();
}

class _EditLayoutScreenState extends State<EditLayoutScreen> {
  late PadLayout _layout = widget.initial;
  PadControl _selected = PadControl.leftStick;
  bool _changed = false;
  bool _panelAtBottom = false;

  final Map<int, Offset> _fingers = {};

  /// From the finger to the centre of the control it is dragging.
  Offset? _grab;

  /// Finger distance and control size when a pinch began.
  (double, double)? _pinch;

  void _place(Size screen, {Offset? center, double? scale}) {
    final old = _layout.placementOf(_selected, screen);
    var next = _layout.place(
      _selected,
      Placement(
        center ?? old.center,
        (scale ?? old.scale).clamp(Placement.minScale, Placement.maxScale),
      ),
    );
    // Remember the visible position, so that a control pushed past the edge
    // follows the finger back straight away.
    final visible = next.rectOf(_selected, screen).center;
    next = next.place(
      _selected,
      Placement(
        Offset(visible.dx / screen.width, visible.dy / screen.height),
        next.placementOf(_selected, screen).scale,
      ),
    );
    setState(() {
      _layout = next;
      _changed = true;
    });
  }

  void _down(PointerDownEvent e, Size screen) {
    _fingers[e.pointer] = e.localPosition;
    if (_fingers.length == 2) {
      final [a, b] = _fingers.values.toList();
      _grab = null;
      _pinch = ((a - b).distance, _layout.placementOf(_selected, screen).scale);
      return;
    }
    if (_fingers.length > 1) return;
    // The last one drawn is on top. Small buttons get a little extra reach.
    for (final reach in const [0.0, 12.0]) {
      for (final control in PadControl.values.reversed) {
        final rect = _layout.rectOf(control, screen);
        if (!rect.inflate(reach).contains(e.localPosition)) continue;
        setState(() {
          _selected = control;
          _grab = rect.center - e.localPosition;
        });
        return;
      }
    }
  }

  void _move(PointerMoveEvent e, Size screen) {
    if (!_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.localPosition;
    if (_pinch case (final distance, final scale)
        when _fingers.length == 2 && distance > 0) {
      final [a, b] = _fingers.values.toList();
      _place(screen, scale: scale * (a - b).distance / distance);
    } else if (_grab case final grab?) {
      final center = e.localPosition + grab;
      _place(
        screen,
        center: Offset(center.dx / screen.width, center.dy / screen.height),
      );
    }
  }

  void _up(PointerEvent e) => setState(() {
    _fingers.remove(e.pointer);
    _grab = null;
    _pinch = null;
  });

  Future<void> _close() async {
    if (_changed) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Discard your changes?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.pop(context);
  }

  void _save() {
    widget.onSave(_layout);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        body: PadArea(
          builder: (context, screen) {
            final overlapping = _layout.overlapping(screen);
            return Stack(
              children: [
                Positioned.fill(
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) => _down(e, screen),
                    onPointerMove: (e) => _move(e, screen),
                    onPointerUp: _up,
                    onPointerCancel: _up,
                    child: IgnorePointer(child: _preview(screen, overlapping)),
                  ),
                ),
                Align(
                  alignment: _panelAtBottom
                      ? Alignment.bottomCenter
                      : Alignment.topCenter,
                  // Out of the way while a control is being dragged under it.
                  child: IgnorePointer(
                    ignoring: _fingers.isNotEmpty,
                    child: Opacity(
                      opacity: _fingers.isEmpty ? 1 : 0.25,
                      child: _panel(screen, overlapping.isNotEmpty),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _preview(Size screen, Set<PadControl> overlapping) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Positioned.fromRect(
          rect: PadLayout.hostNameRect(screen),
          child: const Center(child: Text('Laptop name')),
        ),
        for (final control in PadControl.values)
          PlacedControl(
            layout: _layout,
            control: control,
            screen: screen,
            child: _sample(control),
          ),
        for (final control in PadControl.values)
          if (control == _selected || overlapping.contains(control))
            Positioned.fromRect(
              rect: _layout.rectOf(control, screen),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: overlapping.contains(control)
                        ? colors.error
                        : colors.primary,
                    width: control == _selected ? 3 : 1.5,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
      ],
    );
  }

  /// The real control, just not connected to anything.
  Widget _sample(PadControl control) => padControl(
    control,
    onButton: (_, _) {},
    onTrigger: (_, _) {},
    onStick: (_, _) {},
    onHat: (_) {},
  );

  Widget _panel(Size screen, bool overlap) {
    final scale = _layout.placementOf(_selected, screen).scale;
    return Card(
      margin: const EdgeInsets.all(6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: Text(
                      '${_selected.label}  ${(scale * 100).round()}%',
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      min: Placement.minScale,
                      max: Placement.maxScale,
                      value: scale,
                      onChanged: (value) => _place(screen, scale: value),
                    ),
                  ),
                ],
              ),
              if (overlap)
                Text(
                  'Controls outlined in red overlap.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              // Wraps instead of overflowing when the phone uses large text.
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: 'Move this panel',
                    icon: Icon(
                      _panelAtBottom
                          ? Icons.vertical_align_top
                          : Icons.vertical_align_bottom,
                    ),
                    onPressed: () =>
                        setState(() => _panelAtBottom = !_panelAtBottom),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _layout = const PadLayout();
                      _changed = true;
                    }),
                    child: const Text('Reset all'),
                  ),
                  TextButton(onPressed: _close, child: const Text('Cancel')),
                  FilledButton(onPressed: _save, child: const Text('Save')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
