import 'dart:io';

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/common/widgets/windows_wheel.dart';
import 'package:PiliPlus/services/windows_media.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends AutomatedTestWidgetsFlutterBinding {
  @override
  void dispatchEvent(PointerEvent event, HitTestResult? hitTestResult) {
    if (event is PointerScrollEvent && hitTestResult != null) {
      WindowsWheel.register(event, hitTestResult);
    }
    super.dispatchEvent(event, hitTestResult);
  }
}

class _Handler extends BaseAudioHandler {
  final calls = <Object>[];
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> skipToNext() async => calls.add('next');
  @override
  Future<void> seek(Duration position) async => calls.add(position);
}

void main() {
  final binding = _Binding();
  test('连续缩放复用封面解码尺寸且不降低分辨率', () {
    expect(coverDecodeSize(null), isNull);
    expect(coverDecodeSize(48), 48);
    final keys = <int>{};
    for (var px = 100; px <= 400; px++) {
      final decoded = coverDecodeSize(px)!;
      expect(decoded, inInclusiveRange(px, px + 31));
      keys.add(decoded);
    }
    expect(keys.length, 15);
  });
  testWidgets('wheel accumulates ticks, reverses and clamps', (tester) async {
    final controller = ScrollController();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ScrollConfiguration(
          behavior: const CustomScrollBehavior(),
          child: ListView(
            controller: controller,
            children: const [SizedBox(height: 2000)],
          ),
        ),
      ),
    );
    void wheel(double dy) => binding.handlePointerEvent(
      PointerScrollEvent(
        position: const Offset(100, 100),
        scrollDelta: Offset(0, dy),
      ),
    );
    wheel(100);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(controller.offset, inExclusiveRange(0, 100));
    wheel(100);
    await tester.pumpAndSettle();
    expect(controller.offset, 200);
    wheel(100);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    final before = controller.offset;
    wheel(-40);
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(before - 40, 0.01));
    wheel(-2000);
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  }, skip: !Platform.isWindows);

  testWidgets(
    'Windows media follows playback and filters live and stale commands',
    (tester) async {
      const channel = MethodChannel('piliplus/windows_media');
      final messenger = binding.defaultBinaryMessenger;
      final updates = <MethodCall>[];
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => updates.add(call),
      );
      Future<void> send(String method, [int? value]) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(method, value)),
          null,
        );
      }

      final handler = _Handler();
      WindowsMedia.attach(handler);
      handler.mediaItem.add(
        const MediaItem(
          id: '1',
          title: 'video',
          duration: Duration(seconds: 60),
        ),
      );
      handler.playbackState.add(
        PlaybackState(processingState: .ready, playing: true),
      );
      await tester.pump();
      expect(updates.first.arguments['title'], 'video');
      expect(updates.last.arguments['playing'], true);
      await send('next');
      await send('seek', 1200);
      handler.mediaItem.add(
        const MediaItem(id: '2', title: 'live', isLive: true),
      );
      await tester.pump();
      await send('next');
      await send('seek', 500);
      await send('pause');
      handler.mediaItem.add(null);
      await tester.pump();
      expect(updates.last.method, 'clear');
      await send('pause');
      expect(handler.calls, [
        'next',
        const Duration(milliseconds: 1200),
        'pause',
      ]);
    },
  );
}
