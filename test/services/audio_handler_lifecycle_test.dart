import 'dart:io' show Platform;

import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:audio_service/audio_service.dart' show AudioProcessingState;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _TestVideoData extends VideoDetailData {
  _TestVideoData()
    : super(
        title: 'Background',
        duration: 3600,
        pages: const [],
      );
}

void main() {
  late VideoPlayerServiceHandler handler;

  setUpAll(() async {
    Hive.init('.dart_tool/audio_handler_test_hive');
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
  });

  setUp(() {
    VideoPlayerServiceHandler.resetForTesting();
    handler = VideoPlayerServiceHandler()
      ..enableBackgroundPlay = true
      ..onVideoDetailChange(_TestVideoData(), 1, 'test')
      ..beginTransition()
      ..endTransition(playing: true);
  });

  tearDown(() {
    handler.clear();
  });

  tearDownAll(() async {
    await Hive.close();
  });

  test(
    'a delayed stale pause cannot overwrite a newer playing state',
    () async {
      handler
        ..onUpdateState(
          PlayerStatus.paused,
          false,
          false,
          position: const Duration(minutes: 5),
          speed: 1,
        )
        ..onUpdateState(
          PlayerStatus.playing,
          false,
          false,
          position: const Duration(minutes: 5, seconds: 1),
          speed: 1,
        );

      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(handler.playbackState.value.playing, isTrue);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.ready,
      );
    },
  );

  test('completion transition and next play keep playing true', () {
    handler
      ..beginTransition()
      ..onUpdateState(
        PlayerStatus.completed,
        false,
        false,
        position: const Duration(minutes: 30),
        speed: 1,
      )
      ..onUpdateState(
        PlayerStatus.playing,
        false,
        false,
        position: Duration.zero,
        speed: 1,
      );

    expect(handler.playbackState.value.playing, isTrue);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
  });

  test('successful recovery returns the notification to ready', () {
    handler
      ..beginTransition()
      ..onMediaError();

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.buffering,
    );
    expect(handler.playbackState.value.playing, isTrue);

    handler.resumeFromMediaError();

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(handler.playbackState.value.playing, isTrue);
  });

  test('failed recovery releases the foreground session', () {
    handler
      ..beginTransition()
      ..endTransition(playing: false);

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    expect(handler.playbackState.value.playing, isFalse);
  });

  test('user pause is not turned back into buffering', () async {
    handler
      ..beginTransition()
      ..endTransition(playing: true)
      ..pause()
      ..onUpdateState(
        PlayerStatus.paused,
        false,
        false,
        position: const Duration(minutes: 30),
        speed: 1,
        debugLabel: 'onVideoPaused',
      );

    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(handler.playbackState.value.playing, isFalse);
  });

  test('stale playing state after manual pause does not resume', () async {
    (handler..shouldKeepAlive = () => true)
      ..onPlay = Future<void>.value
      ..pause();

    handler.onUpdateState(
      PlayerStatus.playing,
      false,
      false,
      position: const Duration(minutes: 30),
      speed: 1,
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(handler.playbackState.value.playing, isFalse);
  });

  test('interruption pause is not overwritten by buffering', () {
    handler
      ..pauseForInterruption()
      ..onUpdateState(
        PlayerStatus.paused,
        true,
        false,
        position: const Duration(minutes: 30),
        speed: 1,
      );

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(handler.playbackState.value.playing, isFalse);
  });

  test('compact notification buttons always refer to available controls', () {
    for (final episodes in [false, true]) {
      handler.hasEpisodes = () => episodes;
      handler.restoreMediaSession(
        position: Duration.zero,
        speed: 1,
        playing: true,
        buffering: false,
      );
      final state = handler.playbackState.value;
      expect(state.controls.length, episodes ? 5 : 3);
      expect(
        state.androidCompactActionIndices,
        episodes ? [1, 2, 3] : [0, 1, 2],
      );
    }
  });

  test('local Windows play resumes after a media key pause', () async {
    await handler.pause();
    handler
      ..onLocalPlayRequested()
      ..onUpdateState(
        PlayerStatus.playing,
        false,
        false,
        position: Duration.zero,
        speed: 1,
      );
    expect(handler.playbackState.value.playing, isTrue);
  }, skip: !Platform.isWindows);

  test('manual pause publishes immediately', () {
    handler.onUpdateState(
      PlayerStatus.playing,
      false,
      false,
      position: const Duration(minutes: 30),
      speed: 1,
    );
    final before = handler.playbackState.value;

    handler.pause();

    expect(handler.playbackState.value, isNot(same(before)));
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(handler.playbackState.value.playing, isFalse);
  });

  test('media session restore keeps the latest position', () {
    handler.restoreMediaSession(
      position: const Duration(minutes: 42, seconds: 7),
      speed: 1.5,
      playing: true,
      buffering: false,
    );

    expect(handler.mediaItem.value?.id, '1test');
    expect(
      handler.playbackState.value.updatePosition,
      const Duration(minutes: 42, seconds: 7),
    );
    expect(handler.playbackState.value.playing, isTrue);
    expect(handler.playbackState.value.speed, 1.5);
  });

  test('background retry window is bounded', () {
    expect(
      VideoPlayerServiceHandler.backgroundRetryWindow,
      const Duration(minutes: 10),
    );
  });

  group('notification seek controls', () {
    late List<Duration> seeks;

    setUp(() {
      seeks = [];
      handler.onSeek = (position) {
        seeks.add(position);
        return Future<void>.value();
      };
    });

    test('rewind and fast-forward move by ten seconds', () async {
      handler.onUpdateState(
        PlayerStatus.playing,
        false,
        false,
        position: const Duration(minutes: 30),
        speed: 1,
      );

      await handler.rewind();
      await handler.fastForward();

      expect(seeks, hasLength(2));
      expect(
        seeks[0].inMilliseconds,
        closeTo(
          const Duration(minutes: 29, seconds: 50).inMilliseconds,
          10,
        ),
      );
      expect(
        seeks[1].inMilliseconds,
        closeTo(
          const Duration(minutes: 30).inMilliseconds,
          10,
        ),
      );
      expect(
        handler.playbackState.value.updatePosition.inMilliseconds,
        closeTo(const Duration(minutes: 30).inMilliseconds, 10),
      );
    });

    test('consecutive seeks use the newly requested position', () async {
      handler.onUpdateState(
        PlayerStatus.playing,
        false,
        false,
        position: const Duration(minutes: 5),
        speed: 1,
      );

      await handler.fastForward();
      await handler.fastForward();

      expect(seeks, [
        const Duration(minutes: 5, seconds: 10),
        const Duration(minutes: 5, seconds: 20),
      ]);
    });

    test('seeks stay inside the media bounds', () async {
      handler.onUpdateState(
        PlayerStatus.playing,
        false,
        false,
        position: Duration.zero,
        speed: 1,
      );
      await handler.rewind();

      handler.onUpdateState(
        PlayerStatus.playing,
        false,
        false,
        position: const Duration(hours: 1),
        speed: 1,
      );
      await handler.fastForward();

      expect(seeks, [Duration.zero, const Duration(hours: 1)]);
    });
  });
}
