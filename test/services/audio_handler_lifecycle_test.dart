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
    handler = VideoPlayerServiceHandler();
    handler.enableBackgroundPlay = true;
    handler.onVideoDetailChange(_TestVideoData(), 1, 'test');
    handler.beginTransition();
    handler.endTransition(playing: true);
  });

  tearDown(() {
    handler.clear();
  });

  tearDownAll(() async {
    await Hive.close();
  });

  test('successful recovery returns the notification to ready', () {
    handler.beginTransition();
    handler.onMediaError();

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
    handler.beginTransition();
    handler.endTransition(playing: false);

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    expect(handler.playbackState.value.playing, isFalse);
  });

  test('user pause is not turned back into buffering', () async {
    handler.beginTransition();
    handler.endTransition(playing: true);
    handler.pause();
    handler.onUpdateState(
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
    handler.shouldKeepAlive = () => true;
    handler.onPlay = Future<void>.value;
    handler.pause();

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
    handler.pauseForInterruption();
    handler.onUpdateState(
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

  test('background retry window is bounded', () {
    expect(
      VideoPlayerServiceHandler.backgroundRetryWindow,
      const Duration(minutes: 10),
    );
  });
}
