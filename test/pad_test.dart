import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepad/controls.dart';
import 'package:gamepad/edit_layout_screen.dart';
import 'package:gamepad/pad_layout.dart';
import 'package:gamepad/pad_screen.dart';
import 'package:gamepad/pad_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('report', () {
    test('neutral state', () {
      expect(PadState().toReport(), [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 8, 0, 0]);
    });

    test('every field lands in its own bytes', () {
      final pad = PadState()
        ..leftStick = const Offset(1, -1)
        ..rightStick = const Offset(-1, 1)
        ..leftTrigger = 1
        ..rightTrigger = 0.5
        ..hat = 2
        ..buttons.addAll([PadButton.a, PadButton.r3]);
      expect(pad.toReport(), [
        0xFF, 0x7F, 0x01, 0x80, // left stick
        0x01, 0x80, 0xFF, 0x7F, // right stick
        255, 128, // triggers
        2, // D-pad
        0x01, 0x04, // buttons: bit 0 and bit 10
      ]);
    });
  });

  test('D-pad directions run clockwise from up', () {
    const touches = [
      Offset(0, -50), Offset(40, -40), Offset(50, 0), Offset(40, 40), //
      Offset(0, 50), Offset(-40, 40), Offset(-50, 0), Offset(-40, -40),
    ];
    expect(
      [for (final t in touches) hatFromTouch(t, 60)],
      [
        0, 1, 2, 3, 4, 5, 6, 7, //
      ],
    );
    expect(hatFromTouch(const Offset(3, 3), 60), PadState.hatNeutral);
  });

  test('stick stays inside its circle', () {
    expect(stickFromTouch(const Offset(500, 0), 50), const Offset(1, 0));
    expect(
      stickFromTouch(const Offset(300, 300), 50).distance,
      closeTo(1, 1e-9),
    );
  });

  test('trigger follows the slide', () {
    expect(triggerFromSlide(0, 56), triggerTap);
    expect(triggerFromSlide(24, 56), closeTo(0.8, 0.01));
    expect(triggerFromSlide(48, 56), 1);
    expect(triggerFromSlide(-14, 56), closeTo(0.3, 0.01));
    expect(triggerFromSlide(-30, 56), 0);
  });

  testWidgets('stick reports are limited, button reports are not', (
    tester,
  ) async {
    final sent = <Uint8List>[];
    final pad = PadState();
    final sender = ReportSender(pad, sent.add);
    for (var i = 1; i <= 10; i++) {
      pad.leftStick = Offset(i / 10, 0);
      sender.axisChanged();
    }
    expect(sent, hasLength(1));

    pad.buttons.add(PadButton.a);
    sender.buttonChanged();
    pad.buttons.remove(PadButton.a);
    sender.buttonChanged();
    expect(sent.map((r) => r[11]), [0, 1, 0]);
    // The button report already carried the newest stick position.
    expect(sent.last.sublist(0, 2), [0xFF, 0x7F]);
    sender.stop();
  });

  testWidgets('repeats the state to keep the link awake until stopped', (
    tester,
  ) async {
    final sent = <Uint8List>[];
    final sender = ReportSender(PadState()..hat = 2, sent.add)..start();
    for (var i = 0; i < 10; i++) {
      await tester.pump(ReportSender.repeatInterval);
    }
    expect(sent, hasLength(11));
    expect(sent.last[10], 2);
    sender.stop();
    await tester.pump(const Duration(seconds: 1));
    expect(sent, hasLength(11));
  });

  group('pad screen', () {
    late List<Uint8List> sent;

    Future<void> pump(
      WidgetTester tester,
      Size size, [
      PadLayout layout = const PadLayout(),
    ]) async {
      sent = [];
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (_) async => null,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PadScreen(
            hostName: 'A laptop with quite a long Bluetooth name',
            layout: layout,
            onReport: sent.add,
            onEditLayout: () {},
            onDisconnect: () {},
          ),
        ),
      );
    }

    testWidgets('several fingers at once', (tester) async {
      await pump(tester, const Size(870, 393));
      final stick = tester.getCenter(find.byType(Stick).first);
      final left = await tester.startGesture(stick, pointer: 1);
      await left.moveTo(stick + const Offset(200, 0));
      final rt = await tester.startGesture(
        tester.getCenter(find.text('RT')),
        pointer: 2,
      );
      expect(sent.last[9], 153, reason: 'a tap is a 60% press');
      await rt.moveBy(const Offset(0, 100));
      final a = await tester.startGesture(
        tester.getCenter(find.text('A')),
        pointer: 3,
      );
      expect(sent.last, [0xFF, 0x7F, 0, 0, 0, 0, 0, 0, 0, 255, 8, 1, 0]);

      // Slide the thumb from A to B without lifting.
      await a.moveTo(tester.getCenter(find.text('B')));
      expect(sent.last[11], 2);

      await a.up();
      await rt.up();
      await left.up();
      await tester.pump(ReportSender.interval);
      expect(sent.last, PadState().toReport());
    });

    testWidgets('triggers are independent and release to zero', (tester) async {
      await pump(tester, const Size(870, 393));
      final lt = await tester.startGesture(
        tester.getCenter(find.text('LT')),
        pointer: 1,
      );
      final rt = await tester.startGesture(
        tester.getCenter(find.text('RT')),
        pointer: 2,
      );
      await lt.moveBy(const Offset(0, -14));
      await rt.moveBy(const Offset(0, 60));
      await tester.pump(ReportSender.interval);
      expect(sent.last.sublist(8, 10), [closeTo(77, 3), 255]);
      await lt.up();
      expect(sent.last.sublist(8, 10), [0, 255]);
      await rt.up();
      expect(sent.last, PadState().toReport());
    });

    testWidgets('leaving the app releases everything', (tester) async {
      await pump(tester, const Size(870, 393));
      await tester.startGesture(tester.getCenter(find.text('A')));
      expect(sent.last[11], 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(sent.last, PadState().toReport());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    for (final size in const [
      Size(640, 360),
      Size(870, 393),
      Size(1280, 800),
    ]) {
      testWidgets('controls do not overlap at $size', (tester) async {
        await pump(tester, size);
        final rects = [
          for (final type in [HoldButton, Trigger, DPad, Stick, FaceButtons])
            for (final e in find.byType(type).evaluate())
              tester.getRect(find.byWidget(e.widget)),
        ];
        expect(rects, hasLength(13));
        final screen = Offset.zero & size;
        for (var i = 0; i < rects.length; i++) {
          expect(screen.expandToInclude(rects[i]), screen, reason: '$i');
          for (var j = i + 1; j < rects.length; j++) {
            expect(rects[i].overlaps(rects[j]), isFalse, reason: '$i $j');
          }
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('moved and enlarged controls work where they are put', (
      tester,
    ) async {
      final layout = const PadLayout()
          .place(PadControl.lb, const Placement(Offset(0.5, 0.75), 2))
          .place(PadControl.rt, const Placement(Offset(0.2, 0.2), 1.5));
      await pump(tester, const Size(870, 393), layout);

      final lb = await tester.startGesture(const Offset(435, 340));
      expect(sent.last[11], 1 << PadButton.lb.index);
      await lb.up();

      // A bigger trigger takes a proportionally longer slide.
      final rt = await tester.startGesture(const Offset(174, 79));
      expect(sent.last[9], 153);
      await rt.moveBy(const Offset(0, 36));
      await tester.pump(ReportSender.interval);
      expect(sent.last[9], closeTo(204, 2));
      await rt.up();
      expect(sent.last, PadState().toReport());
    });
  });

  group('layout', () {
    const screen = Size(870, 393);

    test('survives saving, and bad data falls back to the default', () {
      final layout = const PadLayout().place(
        PadControl.face,
        const Placement(Offset(0.4, 0.3), 1.25),
      );
      final restored = PadLayout.decode(layout.encode());
      expect(
        restored.rectOf(PadControl.face, screen),
        layout.rectOf(PadControl.face, screen),
      );
      for (final bad in [null, '', '[]', '{"lt":"x"}', '{"lt":[1]}']) {
        expect(PadLayout.decode(bad).custom, isEmpty, reason: '$bad');
      }
      final wild = PadLayout.decode('{"lt":[-5,9,100]}');
      expect(wild.placementOf(PadControl.lt, screen).scale, 2);
    });

    test('controls always stay on the screen', () {
      for (final corner in const [Offset.zero, Offset(1, 1)]) {
        for (final control in PadControl.values) {
          final rect = const PadLayout()
              .place(control, Placement(corner, Placement.maxScale))
              .rectOf(control, screen);
          expect(
            (Offset.zero & screen).expandToInclude(rect),
            Offset.zero & screen,
          );
        }
      }
    });

    test('the default has no overlaps', () {
      for (final size in const [Size(640, 360), screen, Size(1280, 800)]) {
        expect(const PadLayout().overlapping(size), isEmpty, reason: '$size');
      }
    });
  });

  group('layout editor', () {
    const screen = Size(870, 393);
    PadLayout? saved;

    Future<void> open(WidgetTester tester, [Size size = screen]) async {
      saved = null;
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => EditLayoutScreen(
                    initial: const PadLayout(),
                    onSave: (layout) => saved = layout,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('drag, pinch, slider and save', (tester) async {
      await open(tester);
      final before = const PadLayout().rectOf(PadControl.dpad, screen);

      // Grabbed off-centre, the control must not jump to the finger.
      final drag = await tester.startGesture(
        before.center + const Offset(20, 10),
        pointer: 1,
      );
      await drag.moveBy(const Offset(60, -30));
      await drag.up();
      await tester.pump();

      final a = await tester.startGesture(const Offset(350, 250), pointer: 2);
      final b = await tester.startGesture(const Offset(450, 250), pointer: 3);
      await b.moveBy(const Offset(30, 0));
      await a.up();
      await b.up();
      await tester.pump();
      expect(find.textContaining('130%'), findsOneWidget);

      await tester.drag(find.byType(Slider), const Offset(300, 0));
      await tester.pump();
      expect(find.textContaining('200%'), findsOneWidget);
      expect(find.textContaining('overlap'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(saved!.custom.keys, [PadControl.dpad]);
      final after = saved!.rectOf(PadControl.dpad, screen);
      expect(after.width, closeTo(before.width * 2, 0.01));
      expect(after.center.dx, closeTo(before.center.dx + 60, 0.01));
    });

    testWidgets('cancel asks before losing changes', (tester) async {
      await open(tester);
      await tester.drag(find.text('Y'), const Offset(-40, 0));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(EditLayoutScreen), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(saved, isNull);
    });

    testWidgets('reset brings back the default', (tester) async {
      await open(tester, const Size(640, 360));
      expect(tester.takeException(), isNull);
      await tester.drag(find.text('Y'), const Offset(-40, 0));
      await tester.pump();
      await tester.tap(find.text('Reset all'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved!.custom, isEmpty);
    });
  });
}
