import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/utils/windows_stall.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const frame = 'video-frame-info/estimated-smpte-timecode';
  late WindowsStallWatch watch;
  late Map<String, String> properties;
  late List<StallAttempt> attempts;
  late bool eligible;
  late Duration position;
  late List<String> reads;
  Completer<void>? gate;

  setUp(() {
    properties = {
      'audio-pts': '393.724',
      frame: '00:06:33;17',
      'demuxer-cache-duration': '12',
      'pause': 'no',
      'paused-for-cache': 'no',
      'seeking': 'no',
      'vid': '1',
      'aid': '1',
    };
    eligible = true;
    gate = null;
    position = const Duration(milliseconds: 393724);
    attempts = [];
    reads = [];
    watch = WindowsStallWatch(
      eligible: () => eligible,
      position: () => position,
      read: (key) {
        reads.add(key);
        return properties[key] ?? '';
      },
      recover: (attempt, current) async {
        if (gate != null) await gate!.future;
        if (current()) attempts.add(attempt);
      },
    );
  });

  Future<void> ticks(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(WindowsStallWatch.interval);
    }
  }

  testWidgets('healthy playback reads only audio once per two seconds', (
    tester,
  ) async {
    watch
      ..start()
      ..start();
    for (var i = 0; i < 30; i++) {
      properties['audio-pts'] = (394 + 2 * i).toString();
      await ticks(tester, 1);
    }
    expect(reads, List.filled(30, 'audio-pts'));
    expect(attempts, isEmpty);
    watch.stop();
    await ticks(tester, 4);
    expect(reads.length, 30);
  });

  testWidgets(
    'frozen output with advancing UI time uses audio anchor, bounded retries',
    (tester) async {
      watch.start();
      for (var i = 0; i < 30; i++) {
        position += WindowsStallWatch.interval;
        await ticks(tester, 1);
      }
      expect(attempts.map((a) => a.action), StallAction.values);
      expect(attempts.map((a) => a.position.inMilliseconds), [
        393724,
        390724,
        390724,
        390724,
      ]);
      watch.stop();
    },
  );

  testWidgets('two real advances rearm after successful in-place recovery', (
    tester,
  ) async {
    watch.start();
    await ticks(tester, 4);
    expect(attempts.single.action, StallAction.seek);
    for (final pts in ['393.7', '395.7', '397.7']) {
      properties['audio-pts'] = pts;
      await ticks(tester, 1);
    }
    await ticks(tester, 3);
    expect(attempts.last.action, StallAction.seek);
    expect(attempts.last.position, const Duration(milliseconds: 397700));
    watch.stop();
  });

  testWidgets(
    'short stalls and advancing video without audio timestamps are safe',
    (tester) async {
      watch.start();
      await ticks(tester, 3);
      properties.remove('audio-pts');
      for (var i = 0; i < 15; i++) {
        properties[frame] = 'frame $i';
        await ticks(tester, 1);
      }
      properties.remove(frame);
      await ticks(tester, 8);
      expect(attempts, isEmpty);
      watch.stop();
    },
  );

  testWidgets('native seek and cache fill get extra grace', (tester) async {
    properties['paused-for-cache'] = 'yes';
    watch.start();
    for (var i = 0; i < 15; i++) {
      properties['demuxer-cache-duration'] = '${i + 1}';
      await ticks(tester, 1);
    }
    await ticks(tester, 9);
    expect(attempts, isEmpty);
    await ticks(tester, 1);
    expect(attempts.length, 1);
    properties['paused-for-cache'] = 'no';
    properties['seeking'] = 'yes';
    await ticks(tester, 6);
    expect(attempts.length, 1);
    await ticks(tester, 1);
    expect(attempts.last.action, StallAction.rewind);
    watch.stop();
  });

  testWidgets('paused, unselected tracks and excluded modes never recover', (
    tester,
  ) async {
    watch.start();
    eligible = false;
    await ticks(tester, 8);
    expect(reads, isEmpty);
    eligible = true;
    for (final key in ['pause', 'vid', 'aid']) {
      final old = properties[key]!;
      properties[key] = key == 'pause' ? 'yes' : 'no';
      await ticks(tester, 8);
      properties[key] = old;
    }
    expect(attempts, isEmpty);
    watch.stop();
  });

  testWidgets(
    'reopen with no remaining tracks can still renew a failed URL once',
    (tester) async {
      watch.start();
      await ticks(tester, 12);
      expect(attempts.last.action, StallAction.reopen);
      position = Duration.zero;
      properties
        ..remove('audio-pts')
        ..remove(frame)
        ..remove('vid')
        ..remove('aid');
      await ticks(tester, 10);
      expect(attempts.length, 3);
      await ticks(tester, 12);
      expect(attempts.map((a) => a.action), StallAction.values);
      expect(attempts.last.position.inMilliseconds, 390724);
      watch.stop();
    },
  );

  for (final reason in [
    'stop',
    'seek',
    'ineligible',
    'audio',
    'frame',
    'cache',
  ]) {
    testWidgets('queued recovery is cancelled on $reason', (tester) async {
      gate = Completer<void>();
      watch.start();
      await ticks(tester, 10);
      expect(watch.busy, isTrue);
      switch (reason) {
        case 'stop':
          watch.stop();
        case 'seek':
          watch.reset();
        case 'ineligible':
          eligible = false;
        case 'audio':
          properties['audio-pts'] = '398';
        case 'frame':
          properties[frame] = 'changed';
        case 'cache':
          properties['demuxer-cache-duration'] = '24';
      }
      gate!.complete();
      await tester.pump();
      expect(attempts, isEmpty);
      expect(watch.busy, isFalse);
      watch.stop();
    });
  }
}
