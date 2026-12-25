import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Order matters: the index is the button's bit in the HID report.
enum PadButton { a, b, x, y, lb, rb, select, start, guide, l3, r3 }

/// The complete state of the controller at one moment.
class PadState {
  /// D-pad value when nothing is pressed.
  static const hatNeutral = 8;

  /// Stick positions, -1 to 1 on each axis. Down and right are positive.
  Offset leftStick = Offset.zero;
  Offset rightStick = Offset.zero;

  /// Trigger travel, 0 to 1.
  double leftTrigger = 0;
  double rightTrigger = 0;

  /// 0 is up, then clockwise in 45 degree steps to 7 (up-left).
  int hat = hatNeutral;

  final Set<PadButton> buttons = {};

  void reset() {
    leftStick = Offset.zero;
    rightStick = Offset.zero;
    leftTrigger = 0;
    rightTrigger = 0;
    hat = hatNeutral;
    buttons.clear();
  }

  /// Packs the state into the 13 bytes described by REPORT_DESCRIPTOR in
  /// HidGamepad.kt. The two must change together.
  Uint8List toReport() {
    final data = ByteData(13);
    int axis(double v) => (v.clamp(-1.0, 1.0) * 32767).round();
    int trigger(double v) => (v.clamp(0.0, 1.0) * 255).round();

    data
      ..setInt16(0, axis(leftStick.dx), Endian.little)
      ..setInt16(2, axis(leftStick.dy), Endian.little)
      ..setInt16(4, axis(rightStick.dx), Endian.little)
      ..setInt16(6, axis(rightStick.dy), Endian.little)
      ..setUint8(8, trigger(leftTrigger))
      ..setUint8(9, trigger(rightTrigger))
      ..setUint8(10, hat)
      ..setUint16(
        11,
        buttons.fold(0, (bits, b) => bits | 1 << b.index),
        Endian.little,
      );
    return data.buffer.asUint8List();
  }
}

/// Stick position for a touch [offset] from the centre, kept inside the circle.
Offset stickFromTouch(Offset offset, double radius) {
  final v = offset / radius;
  return v.distance > 1 ? v / v.distance : v;
}

/// Trigger travel after sliding [dy] from where the finger landed (down is
/// positive) on a trigger [height] tall.
///
/// A plain tap gives [triggerTap], enough for a game to count it as a press.
/// Sliding down presses harder and sliding up eases off.
double triggerFromSlide(double dy, double height) {
  // Less room upwards, because the triggers sit at the top of the screen.
  final change = dy > 0
      ? dy / (height * 0.85) * (1 - triggerTap)
      : dy / (height * 0.5) * triggerTap;
  return (triggerTap + change).clamp(0.0, 1.0);
}

const triggerTap = 0.6;

/// D-pad direction for a touch [offset] from the centre.
int hatFromTouch(Offset offset, double radius) {
  if (offset.distance < radius * 0.2) return PadState.hatNeutral;
  final clockwiseFromUp = math.atan2(offset.dx, -offset.dy);
  return (clockwiseFromUp / (math.pi / 4)).round() % 8;
}

/// Decides when the state goes out over Bluetooth.
///
/// Button changes are sent at once so that no tap is ever lost. Stick and
/// trigger movement is limited to one report per [interval], which keeps the
/// radio queue short; the latest position always gets sent.
///
/// Between [start] and [stop] the current state is also repeated every
/// [repeatInterval], the way real controllers do. After a short silence the
/// Bluetooth link goes to sleep, and the next press would arrive up to a
/// quarter of a second late. Measured on two phones, 50 ms keeps it awake and
/// 100 ms doesn't always. Games don't notice the repeats.
class ReportSender {
  ReportSender(this.state, this.send);

  static const interval = Duration(milliseconds: 8);
  static const repeatInterval = Duration(milliseconds: 30);

  final PadState state;
  final void Function(Uint8List report) send;

  final Stopwatch _sinceLast = Stopwatch();
  Timer? _pending;
  Timer? _repeat;
  bool _running = false;

  void start() {
    if (_running) return;
    _running = true;
    _flush();
  }

  void stop() {
    _running = false;
    _pending?.cancel();
    _pending = null;
    _repeat?.cancel();
  }

  void buttonChanged() => _flush();

  void axisChanged() {
    if (_pending != null) return;
    final wait = _sinceLast.isRunning
        ? interval - _sinceLast.elapsed
        : Duration.zero;
    if (wait <= Duration.zero) {
      _flush();
    } else {
      _pending = Timer(wait, _flush);
    }
  }

  void _flush() {
    _pending?.cancel();
    _pending = null;
    _sinceLast
      ..reset()
      ..start();
    _repeat?.cancel();
    if (_running) _repeat = Timer(repeatInterval, _flush);
    send(state.toReport());
  }
}
