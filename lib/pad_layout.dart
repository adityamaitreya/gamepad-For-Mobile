import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Everything on the pad that can be moved and resized.
enum PadControl {
  lt('LT', Size(108, 56)),
  lb('LB', Size(108, 56)),
  rb('RB', Size(108, 56)),
  rt('RT', Size(108, 56)),
  leftStick('Left stick', Size(170, 170)),
  dpad('D-pad', Size(146, 146)),
  face('A B X Y', Size(182, 182)),
  rightStick('Right stick', Size(146, 146)),
  l3('L3', Size(56, 44)),
  r3('R3', Size(56, 44)),
  select('Select', Size(48, 48)),
  guide('Guide', Size(48, 48)),
  start('Start', Size(48, 48));

  const PadControl(this.label, this.baseSize);

  final String label;

  /// Size at 100%, in layout units. See [PadLayout.unitFor].
  final Size baseSize;
}

/// Where a control sits: its centre as a fraction of the screen, and its size
/// relative to normal.
class Placement {
  const Placement(this.center, this.scale);

  static const minScale = 0.6;
  static const maxScale = 2.0;

  final Offset center;
  final double scale;
}

/// The player's arrangement. Controls that were never touched keep their
/// default place, which adapts to the shape of the screen.
class PadLayout {
  const PadLayout([this.custom = const {}]);

  /// Reads a saved layout. Anything unreadable falls back to the default, so a
  /// damaged setting can never leave the player without controls.
  factory PadLayout.decode(String? text) {
    if (text == null) return const PadLayout();
    final custom = <PadControl, Placement>{};
    try {
      final saved = jsonDecode(text) as Map<String, Object?>;
      for (final control in PadControl.values) {
        if (saved[control.name] case [
          final num x,
          final num y,
          final num scale,
        ]) {
          custom[control] = Placement(
            Offset(x.clamp(0, 1).toDouble(), y.clamp(0, 1).toDouble()),
            scale.clamp(Placement.minScale, Placement.maxScale).toDouble(),
          );
        }
      }
    } on Object {
      return const PadLayout();
    }
    return PadLayout(custom);
  }

  final Map<PadControl, Placement> custom;

  String encode() => jsonEncode({
    for (final MapEntry(key: control, value: p) in custom.entries)
      control.name: [p.center.dx, p.center.dy, p.scale],
  });

  PadLayout place(PadControl control, Placement placement) =>
      PadLayout({...custom, control: placement});

  Placement placementOf(PadControl control, Size screen) =>
      custom[control] ?? Placement(_defaultCenter(control, screen), 1);

  /// The control's area on a screen of this size, always fully visible.
  Rect rectOf(PadControl control, Size screen) {
    final placement = placementOf(control, screen);
    final size = control.baseSize * (unitFor(screen) * placement.scale);
    double keepInside(double center, double extent, double limit) =>
        extent >= limit
        ? limit / 2
        : center.clamp(extent / 2, limit - extent / 2);
    return Rect.fromCenter(
      center: Offset(
        keepInside(
          placement.center.dx * screen.width,
          size.width,
          screen.width,
        ),
        keepInside(
          placement.center.dy * screen.height,
          size.height,
          screen.height,
        ),
      ),
      width: size.width,
      height: size.height,
    );
  }

  /// Controls whose touch area is partly covered by another one or by the
  /// laptop name at the top.
  Set<PadControl> overlapping(Size screen) {
    // Edges may touch without stealing each other's presses.
    final rects = {
      for (final c in PadControl.values) c: rectOf(c, screen).deflate(0.5),
    };
    final name = hostNameRect(screen);
    return {
      for (final MapEntry(key: a, value: rect) in rects.entries)
        if (rect.overlaps(name) ||
            rects.entries.any((b) => b.key != a && b.value.overlaps(rect)))
          a,
    };
  }

  /// Size of one layout unit. 850 is the narrowest width at which neighbouring
  /// controls don't touch in the default layout.
  static double unitFor(Size screen) =>
      math.min(screen.height / 393, screen.width / 850);

  /// Space kept for the laptop name, which opens the menu.
  static Rect hostNameRect(Size screen) => Rect.fromLTWH(
    screen.width * 0.36,
    4 * unitFor(screen),
    screen.width * 0.28,
    48,
  );

  static Offset _defaultCenter(PadControl control, Size screen) {
    final unit = unitFor(screen);
    final shoulderY = 38 * unit / screen.height;
    final outer = 74 * unit / screen.width;
    final inner = 192 * unit / screen.width;
    return switch (control) {
      PadControl.lt => Offset(outer, shoulderY),
      PadControl.lb => Offset(inner, shoulderY),
      PadControl.rb => Offset(1 - inner, shoulderY),
      PadControl.rt => Offset(1 - outer, shoulderY),
      PadControl.leftStick => const Offset(0.14, 0.58),
      PadControl.dpad => const Offset(0.335, 0.76),
      PadControl.face => const Offset(0.86, 0.58),
      PadControl.rightStick => const Offset(0.665, 0.76),
      PadControl.l3 => const Offset(0.335, 0.42),
      PadControl.r3 => const Offset(0.665, 0.42),
      PadControl.select => const Offset(0.43, 0.42),
      PadControl.guide => const Offset(0.5, 0.42),
      PadControl.start => const Offset(0.57, 0.42),
    };
  }
}

/// The part of the screen used by the pad. The editor uses it as well, so that
/// controls end up exactly where they were put.
class PadArea extends StatelessWidget {
  const PadArea({super.key, required this.builder});

  final Widget Function(BuildContext context, Size size) builder;

  @override
  Widget build(BuildContext context) {
    // Same inset on both sides, so the camera cutout doesn't shift the layout.
    final cutout = MediaQuery.viewPaddingOf(context);
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: math.max(cutout.left, cutout.right),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            builder(context, constraints.biggest),
      ),
    );
  }
}

/// Puts [child] where [layout] wants [control]. The whole control is scaled,
/// including its text and how far a finger has to slide.
class PlacedControl extends StatelessWidget {
  const PlacedControl({
    super.key,
    required this.layout,
    required this.control,
    required this.screen,
    required this.child,
  });

  final PadLayout layout;
  final PadControl control;
  final Size screen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned.fromRect(
      rect: layout.rectOf(control, screen),
      child: FittedBox(
        child: SizedBox.fromSize(
          size: control.baseSize * PadLayout.unitFor(screen),
          child: child,
        ),
      ),
    );
  }
}
