import 'dart:io';

import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pb.dart' show DetailItem;
import 'package:PiliPlus/pages/audio/audio_layout.dart';
import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/services/windows_media.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('long descriptions scroll independently of playback', (
    tester,
  ) async {
    for (final size in [
      const Size(1500, 900),
      const Size(610, 260),
      const Size(390, 700),
    ]) {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: AudioLayout(
            wide: size.width > size.height,
            cover: const SizedBox.square(dimension: 320),
            controls: const SizedBox(height: 144, child: Text('controls')),
            actions: const SizedBox(height: 48, child: Text('actions')),
            info: const SizedBox(height: 2000, child: Text('description')),
          ),
        ),
      );
      final before = tester.getCenter(find.text('controls'));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -80),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('controls')), before);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('listener metadata, system pause, local resume and skip', (
    tester,
  ) async {
    const channel = MethodChannel('piliplus/windows_media');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    var next = 0;
    final handler = VideoPlayerServiceHandler()
      ..hasEpisodes = (() => true)
      ..onPause = (() async {})
      ..onSkipToNext = (() async {
        next++;
      });
    WindowsMedia.attach(handler);
    final item = DetailItem();
    item.ensureArc()
      ..title = 'track'
      ..duration = Int64(90);
    item.ensureOwner().name = 'artist';
    handler.onVideoDetailChange(item, 42, 'audio');
    void publish() => handler.onUpdateState(
      .playing,
      false,
      false,
      position: const Duration(seconds: 5),
      speed: 1,
    );
    publish();
    await tester.pump();
    expect(calls.first.arguments['title'], 'track');
    expect(calls.first.arguments['duration'], 90000);
    Future<void> send(String method) async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method)),
        null,
      );
      await tester.pump();
    }

    await send('pause');
    expect(calls.last.arguments['playing'], false);
    handler.onLocalPlayRequested();
    publish();
    await tester.pump();
    expect(calls.last.arguments['playing'], true);
    await send('next');
    expect(next, 1);
    handler
      ..onVideoDetailDispose('audio')
      ..clearIfNeeded();
    await tester.pump();
    expect(calls.last.method, 'clear');
  }, skip: !Platform.isWindows);
}
