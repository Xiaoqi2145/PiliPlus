import 'package:PiliPlus/common/widgets/gesture/immediate_tap_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/gesture/player_gesture_recognizer.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const point = Offset(100, 100);
  const window = Duration(milliseconds: 160);
  late List<String> events;

  Future<void> mount(
    WidgetTester tester, {
    bool pip = false,
    bool enabled = true,
  }) async {
    events = [];
    final tap = ImmediateTapGestureRecognizer(
      onTapUp: (_) => events.add('tap'),
      onDoubleTap: enabled ? (_) => events.add('double') : null,
    );
    final hold = LongPressGestureRecognizer(
      duration: const Duration(milliseconds: 300),
    )..onLongPressStart = (_) => events.add('hold');
    final scale =
        (pip ? ScaleGestureRecognizer() : PlayerScaleGestureRecognizer())
          ..onStart = (_) => events.add('scale');
    addTearDown(() {
      tap.dispose();
      hold.dispose();
      scale.dispose();
    });
    await tester.pumpWidget(
      Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          tap.addPointer(event);
          if (!pip && enabled) hold.addPointer(event);
          scale.addPointer(event);
        },
      ),
    );
  }

  testWidgets('single tap waits exactly 160 ms', (tester) async {
    await mount(tester);
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 159));
    expect(events, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(events, ['tap']);
  });

  testWidgets('disabled double tap dispatches immediately', (tester) async {
    await mount(tester, enabled: false);
    await tester.tapAt(point);
    await tester.tapAt(point);
    expect(events, ['tap', 'tap']);
  });

  testWidgets('second press can become a long press', (tester) async {
    await mount(tester);
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 100));
    final second = await tester.startGesture(point);
    await tester.pump(const Duration(milliseconds: 310));
    await second.up();
    await tester.pump(window);
    expect(events, ['hold']);
  });

  testWidgets('cancelled second press clears both taps', (tester) async {
    await mount(tester);
    await tester.tapAt(point);
    final second = await tester.startGesture(point);
    await second.cancel();
    await tester.pump(window);
    expect(events, isEmpty);
    await tester.tapAt(point);
    await tester.pump(window);
    expect(events, ['tap']);
  });

  for (final pip in [false, true]) {
    final mode = pip ? 'PiP' : 'player';
    testWidgets('$mode confirms double tap on up after the window', (
      tester,
    ) async {
      await mount(tester, pip: pip);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 150));
      final second = await tester.startGesture(point);
      await tester.pump(const Duration(milliseconds: 80));
      expect(events, isEmpty);
      await second.up();
      await tester.pump(window);
      expect(events, ['double']);
    });
    testWidgets('$mode second press can become a drag', (tester) async {
      await mount(tester, pip: pip);
      await tester.tapAt(point);
      final second = await tester.startGesture(point);
      await second.moveBy(const Offset(60, 0));
      await second.up();
      await tester.pump(window);
      expect(events, ['scale']);
    });
    testWidgets('$mode second press can become a pinch', (tester) async {
      await mount(tester, pip: pip);
      await tester.tapAt(point);
      final second = await tester.startGesture(point);
      final other = await tester.startGesture(const Offset(200, 100));
      await other.moveBy(const Offset(90, 0));
      await other.up();
      await second.up();
      await tester.pump(window);
      expect(events, ['scale']);
    });
  }
}
