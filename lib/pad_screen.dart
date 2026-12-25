import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'controls.dart';
import 'pad_layout.dart';
import 'pad_state.dart';

/// The controller itself, laid out like an Xbox pad.
class PadScreen extends StatefulWidget {
  const PadScreen({
    super.key,
    required this.hostName,
    required this.layout,
    required this.onReport,
    required this.onEditLayout,
    required this.onDisconnect,
  });

  final String hostName;
  final PadLayout layout;
  final void Function(Uint8List report) onReport;
  final VoidCallback onEditLayout;
  final VoidCallback onDisconnect;

  @override
  State<PadScreen> createState() => _PadScreenState();
}

class _PadScreenState extends State<PadScreen> with WidgetsBindingObserver {
  final PadState _pad = PadState();
  late final ReportSender _sender = ReportSender(
    _pad,
    (report) => widget.onReport(report),
  );

  /// Replaced to rebuild every control in its released state.
  Key _controlsKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sender.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sender.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A call or the notification shade can swallow the finger-up event. Let go
    // of everything so the game isn't left with a button held down.
    if (state == AppLifecycleState.resumed) {
      _sender.start();
      return;
    }
    _pad.reset();
    _sender.buttonChanged();
    if (state != AppLifecycleState.inactive) _sender.stop();
    setState(() => _controlsKey = UniqueKey());
  }

  void _press(PadButton button, bool pressed) {
    pressed ? _pad.buttons.add(button) : _pad.buttons.remove(button);
    _discreteChange(pressed);
  }

  /// Sends first, so the vibration never delays the input.
  void _discreteChange(bool pressed) {
    _sender.buttonChanged();
    if (pressed) HapticFeedback.lightImpact();
  }

  /// Pressing and releasing go out at once; sliding in between is paced.
  void _triggerChange(double before, double after) {
    if (before == 0 || after == 0) {
      _discreteChange(after > 0);
    } else {
      _sender.axisChanged();
    }
  }

  void _trigger(PadControl control, double value) {
    final double before;
    if (control == PadControl.lt) {
      before = _pad.leftTrigger;
      _pad.leftTrigger = value;
    } else {
      before = _pad.rightTrigger;
      _pad.rightTrigger = value;
    }
    _triggerChange(before, value);
  }

  void _stick(PadControl control, Offset value) {
    if (control == PadControl.leftStick) {
      _pad.leftStick = value;
    } else {
      _pad.rightStick = value;
    }
    _sender.axisChanged();
  }

  void _hat(int hat) {
    _pad.hat = hat;
    _discreteChange(hat != PadState.hatNeutral);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: PadArea(
          key: _controlsKey,
          builder: (context, screen) => Stack(
            children: [
              for (final control in PadControl.values)
                PlacedControl(
                  layout: widget.layout,
                  control: control,
                  screen: screen,
                  child: padControl(
                    control,
                    onButton: _press,
                    onTrigger: _trigger,
                    onStick: _stick,
                    onHat: _hat,
                  ),
                ),
              Positioned.fromRect(
                rect: PadLayout.hostNameRect(screen),
                child: Center(child: _hostChip(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hostChip(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.bluetooth_connected, size: 16),
    label: Text(widget.hostName, maxLines: 1, overflow: TextOverflow.ellipsis),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Connected to ${widget.hostName}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Keep playing'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialog);
              widget.onEditLayout();
            },
            child: const Text('Edit layout'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialog);
              widget.onDisconnect();
            },
            child: const Text('Disconnect'),
          ),
        ],
      ),
    ),
  );
}
