import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/utils/android_background_video.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:synchronized/synchronized.dart';

const video = Media('edl://video+audio', extras: {'af': 'volume=1'});
const audio = 'https://cdn.example/audio';

class _Player implements Player {
  @override
  final lock = Lock();
  @override
  final current = [video];
  @override
  final state = PlayerState(
    playing: true,
    position: const Duration(seconds: 80),
    duration: const Duration(minutes: 10),
    rate: 1.75,
  );
  final properties = {'vid': '2', 'aid': '1'};
  final writes = <String>[];
  final loads = <Media>[];
  Completer<void>? pending;

  @override
  String getProperty(String name) => properties[name] ?? '';

  @override
  void setProperty(String name, String value) {
    if (name != 'file-local-options/vid') throw ArgumentError(name);
    writes.add(value);
    properties['vid'] = value;
  }

  @override
  Future<void> replaceSingle(Media media, {bool synchronized = true}) async {
    if (synchronized) throw StateError('nested lock');
    loads.add(media);
    await pending?.future;
    current[0] = media;
    properties['vid'] = media.uri == audio ? 'no' : '2';
  }

  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    state.playing = play;
    await replaceSingle(playable as Media, synchronized: synchronized);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Player player;
  late AndroidBackgroundVideo policy;
  late bool background;
  late bool stable;
  late bool pip;
  AndroidBackgroundVideo create({String? url = audio}) =>
      AndroidBackgroundVideo(
        player: player,
        video: video,
        audioUrl: url,
        inBackground: () => background && !pip,
        canSwitch: () => stable,
      );

  setUp(() {
    background = stable = true;
    pip = false;
    player = _Player();
    policy = create();
  });

  Future<void> advance(WidgetTester tester, int seconds) async {
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }

  testWidgets('PiP entry restores video and blocks background timers', (
    tester,
  ) async {
    policy.update();
    await advance(tester, 2);
    pip = true;
    policy.update();
    await advance(tester, 90);
    expect(player.writes, ['no', '2']);
    expect(player.loads, isEmpty);
  });

  testWidgets('a delayed callback cannot bypass PiP', (tester) async {
    policy.update();
    pip = true;
    await advance(tester, 90);
    expect(player.writes, isEmpty);
    expect(player.loads, isEmpty);
  });

  testWidgets('retry selects the original source after audio handoff', (
    tester,
  ) async {
    policy.update();
    await advance(tester, 61);
    expect(player.current.single.uri, audio);
    expect(policy.prepareRetry(), same(video));
    policy.dispose();
  });

  testWidgets('near EOF does not replace the current episode', (tester) async {
    player.state.position = player.state.duration - const Duration(seconds: 10);
    policy.update();
    await advance(tester, 61);
    expect(player.loads, isEmpty);
  });

  testWidgets('quick return cancels both stages', (tester) async {
    policy.update();
    await advance(tester, 1);
    background = false;
    policy.update();
    await advance(tester, 90);
    expect(player.writes, isEmpty);
    expect(player.loads, isEmpty);
  });

  testWidgets('short stay restores the selected track without a reload', (
    tester,
  ) async {
    policy.update();
    await advance(tester, 2);
    expect(player.writes, ['no']);
    background = false;
    policy.update();
    await advance(tester, 70);
    expect(player.writes, ['no', '2']);
    expect(player.loads, isEmpty);
  });

  testWidgets('long stay preserves extras, position and pause on return', (
    tester,
  ) async {
    policy.update();
    await advance(tester, 2);
    await advance(tester, 58);
    expect(player.current.single.uri, audio);
    expect(player.current.single.start, const Duration(seconds: 80));
    expect(player.current.single.extras, video.extras);
    player.state
      ..playing = false
      ..position = const Duration(seconds: 144);
    background = false;
    policy.update();
    await tester.pump();
    expect(player.current.single.uri, video.uri);
    expect(player.current.single.start, const Duration(seconds: 144));
    expect(player.state.playing, isFalse);
    expect(player.loads.length, 2);
  });

  testWidgets('no independent source only disables video', (tester) async {
    policy = create(url: null)..update();
    await advance(tester, 90);
    expect(player.writes, ['no']);
    expect(player.loads, isEmpty);
  });

  testWidgets('silent, manually disabled and unstable playback are untouched', (
    tester,
  ) async {
    for (final track in ['aid', 'vid', 'busy']) {
      player = _Player();
      if (track == 'busy') {
        stable = false;
      } else {
        player.properties[track] = 'no';
      }
      policy = create()..update();
      await advance(tester, 61);
      policy.dispose();
      expect(player.writes, isEmpty);
      expect(player.loads, isEmpty);
    }
  });

  testWidgets(
    'foreground during replacement restores after the lock releases',
    (tester) async {
      player.pending = Completer<void>();
      policy.update();
      await advance(tester, 61);
      background = false;
      policy.update();
      player.pending!.complete();
      await tester.pump();
      expect(player.loads.map((m) => m.uri), [audio, video.uri]);
    },
  );

  testWidgets('episode replacement cancels stale work', (tester) async {
    policy.update();
    await advance(tester, 2);
    policy.dispose();
    player.current[0] = const Media('next');
    await advance(tester, 90);
    expect(player.current.single.uri, 'next');
    expect(player.loads, isEmpty);
  });

  testWidgets(
    'standalone audio failure returns to video without a retry loop',
    (tester) async {
      policy.update();
      await advance(tester, 61);
      expect(policy.onAudioError(), isTrue);
      await tester.pump();
      await advance(tester, 90);
      expect(player.loads.map((m) => m.uri), [audio, video.uri]);
      expect(policy.onAudioError(), isFalse);
      policy.dispose();
    },
  );

  testWidgets(
    'audio failover retains audio mode and restores updated DASH in PiP',
    (tester) async {
      policy.update();
      await advance(tester, 61);
      const nextAudio = 'https://backup.example/audio';
      const next = Media('edl://video+backup', extras: {'af': 'volume=1'});
      final target = policy.retarget(next, nextAudio);
      expect(target.uri, nextAudio);
      expect(target.extras, video.extras);
      player.current[0] = target;
      pip = true;
      policy.update();
      await tester.pump();
      expect(player.current.single.uri, next.uri);
      expect(player.current.single.start, player.state.position);
      policy.dispose();
    },
  );
}
