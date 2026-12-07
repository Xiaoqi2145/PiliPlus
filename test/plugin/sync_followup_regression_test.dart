// Regression tests for the 2.2.1 sync follow-up fixes.
import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/audio_normalization.dart';
import 'package:PiliPlus/models/video/play/url.dart' show Volume;
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/utils/playback_diagnostics.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempHive;

  setUpAll(() async {
    tempHive = await Directory.systemTemp.createTemp(
      'piliplus-followup-hive-',
    );
    appSupportDirPath = tempHive.path;
    Hive.init(tempHive.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    Request();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempHive.delete(recursive: true);
  });

  group('SeekHandoff', () {
    test('stale positions are rejected until the target arrives', () {
      final handoff = SeekHandoff();
      final generation = handoff.begin(42);
      expect(handoff.hasPending, isTrue);
      // 跳转完成前到达的旧播放位置不能覆盖 UI 目标
      expect(handoff.acceptPosition(10, 42), isFalse);
      expect(handoff.acceptPosition(11, 42), isFalse);
      expect(handoff.hasPending, isTrue);
      // 落在目标附近时交接完成
      expect(handoff.acceptPosition(42, 42), isFalse);
      expect(handoff.hasPending, isFalse);
      expect(handoff.acceptPosition(43, 42), isTrue);
      expect(handoff.isCurrent(generation), isTrue);
    });

    test('a new seek supersedes the previous pending one', () {
      final handoff = SeekHandoff();
      final first = handoff.begin(10);
      final second = handoff.begin(80);
      expect(handoff.isCurrent(first), isFalse);
      expect(handoff.isCurrent(second), isTrue);
      expect(handoff.acceptPosition(10, 10), isFalse);
      expect(handoff.acceptPosition(80, 10), isTrue);
      expect(handoff.hasPending, isFalse);
    });

    test('a clamped/stopped player position eventually releases the gate', () {
      final handoff = SeekHandoff();
      handoff.begin(9999);
      // mpv 把越过末尾的目标截断，且暂停态下位置不再变化：
      // 连续两次上报同一个值时接受它，避免门卡死。
      expect(handoff.acceptPosition(97, 0), isFalse);
      expect(handoff.acceptPosition(97, 0), isTrue);
      expect(handoff.hasPending, isFalse);
    });

    test('explicit clear only releases the current generation', () {
      final handoff = SeekHandoff();
      final stale = handoff.begin(10);
      handoff.begin(20);
      handoff.clear(stale);
      expect(handoff.hasPending, isTrue);
      handoff.clear();
      expect(handoff.hasPending, isFalse);
    });

    test('reset drops the pending target and invalidates generations', () {
      final handoff = SeekHandoff();
      final old = handoff.begin(5);
      handoff.reset();
      expect(handoff.hasPending, isFalse);
      expect(handoff.isCurrent(old), isFalse);
    });
  });

  group('VolumeGainFilter', () {
    test('below 100% uses plain volume and never installs a filter', () {
      final filter = VolumeGainFilter();
      final low = filter.apply(0.5);
      expect(low.playerVolume, 50.0);
      expect(low.afChange, isNull);
      expect(filter.appliedAf, isNull);
    });

    test('above 100% installs the alimiter and removes it when lowered', () {
      final filter = VolumeGainFilter();
      final boost = filter.apply(2.0);
      expect(boost.playerVolume, 100.0);
      expect(boost.afChange, contains('alimiter=level_in='));
      expect(filter.appliedAf, isNotNull);

      // 未变化的增益不重复重建滤镜链
      expect(filter.apply(2.0).afChange, isNull);

      // 取消静音后调低音量：必须显式清空残留的 af 滤镜，
      // 否则实际响度与界面数值不符。
      final lowered = filter.apply(1.0);
      expect(lowered.playerVolume, 100.0);
      expect(lowered.afChange, '');
      expect(filter.appliedAf, isNull);
    });

    test('muting from a boosted volume clears the filter', () {
      final filter = VolumeGainFilter();
      filter.apply(2.0);
      final muted = filter.apply(0);
      expect(muted.playerVolume, 0.0);
      expect(muted.afChange, '');
      expect(filter.appliedAf, isNull);

      // 取消静音时重新按当前音量安装增益
      final unmuted = filter.apply(2.0);
      expect(unmuted.playerVolume, 100.0);
      expect(unmuted.afChange, isNotNull);
      expect(filter.appliedAf, isNotNull);
    });

    test('reset after player recreation allows reinstalling the filter', () {
      final filter = VolumeGainFilter();
      filter.apply(2.0);
      filter.reset();
      expect(filter.appliedAf, isNull);
      final again = filter.apply(2.0);
      expect(again.afChange, isNotNull, reason: 'new Player has no af chain');
    });
  });

  group('AudioNormalization', () {
    test('target loudness is clamped to the -20..-8 LUFS window', () {
      expect(
        AudioNormalization.clampTargetI(-30),
        AudioNormalization.minTargetI,
      );
      expect(
        AudioNormalization.clampTargetI(-4),
        AudioNormalization.maxTargetI,
      );
      expect(AudioNormalization.clampTargetI(-13), -13);
      expect(
        AudioNormalization.clampTargetI(null),
        AudioNormalization.defaultTargetI,
      );
      expect(
        AudioNormalization.clampTargetI(double.nan),
        AudioNormalization.defaultTargetI,
      );
    });

    test('formatTargetI keeps integers and half steps readable', () {
      expect(AudioNormalization.formatTargetI(-16), '-16');
      expect(AudioNormalization.formatTargetI(-13.5), '-13.5');
    });

    test('target loudness overrides I while keeping other params', () async {
      // 服务器没有 loudnorm 数据时走 fallback 预设，这里让它也用 loudnorm。
      await GStorage.setting.put(SettingBoxKey.fallbackNormalization, '2');
      addTearDown(
        () => GStorage.setting.put(SettingBoxKey.fallbackNormalization, '0'),
      );
      final param = AudioNormalization.parse(
        null,
        AudioNormalization.loudnorm.param,
        targetI: -13,
      );
      expect(param, contains('I=-13'));
      expect(param, contains('LRA=11'));
      expect(param, contains('TP=-1.5'));
    });

    test('custom loudnorm params take the target loudness', () async {
      await GStorage.setting.put(SettingBoxKey.fallbackNormalization, '2');
      addTearDown(
        () => GStorage.setting.put(SettingBoxKey.fallbackNormalization, '0'),
      );
      final param = AudioNormalization.parse(
        null,
        'loudnorm=I=-16:LRA=11:TP=-1.5',
        targetI: -9.5,
      );
      expect(param, contains('I=-9.5'));
      expect(param, isNot(contains('I=-16')));
    });

    test('dynaudnorm is left untouched by the target loudness', () {
      final param = AudioNormalization.parse(
        null,
        AudioNormalization.dynaudnorm.param,
        targetI: -13,
      );
      expect(param, AudioNormalization.dynaudnorm.param);
    });

    test('server volume keeps its measured data and takes the new target', () {
      final volume = Volume(
        measuredI: -21,
        measuredLra: 7,
        measuredTp: -1,
        measuredThreshold: -34,
        targetOffset: 0,
        targetI: -16,
        targetTp: -1.5,
      );
      final param = AudioNormalization.parse(
        volume,
        AudioNormalization.loudnorm.param,
        targetI: -13,
      );
      expect(param, contains('I=-13'));
      expect(param, contains('measured_I=-21'));
    });
  });

  group('subtitle cache slot', () {
    test('loading a listed local subtitle fills its own slot', () async {
      final temporary = await Directory.systemTemp.createTemp(
        'piliplus-sub-slot-',
      );
      addTearDown(() => temporary.delete(recursive: true));
      final video = VideoDetailController();
      video.subtitles.add(
        LocalSubtitle(
          id: 1,
          lan: 'zh',
          lanDoc: 'Chinese',
          type: 0,
          isAi: false,
          entryDirPath: temporary.path,
        ),
      );
      final file = File('${temporary.path}/cached.subtitle');
      await file.writeAsString(
        '{"body":[{"from":0,"to":1,"content":"cached"}]}',
      );
      final cached = await video.loadFileSubtitle(
        path: file.path,
        fileName: PathUtils.subtitleExt,
        cacheIndex: 0,
      );
      expect(cached, isNotNull);
      expect(video.vttSubtitles[0], cached);
      expect(video.vttSubtitles[video.subtitles.length], isNull);
    });

    test('an imported subtitle keeps its own slot', () async {
      final temporary = await Directory.systemTemp.createTemp(
        'piliplus-sub-import-',
      );
      addTearDown(() => temporary.delete(recursive: true));
      final video = VideoDetailController();
      final imported = File('${temporary.path}/imported.srt');
      await imported.writeAsString(
        '1\n00:00:00,000 --> 00:00:01,000\nimported\n',
      );
      await video.loadFileSubtitle(
        path: imported.path,
        fileName: 'imported.srt',
        cacheIndex: 0,
      );
      expect(video.vttSubtitles[0], (isData: false, id: imported.path));
      expect(video.vttSubtitles[1], isNull);
    });
  });
}
