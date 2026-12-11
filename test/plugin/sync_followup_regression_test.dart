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

    Volume measurement({
      num loudness = -21,
      num peak = -9,
      num range = 7,
      num threshold = -34,
      num offset = 0,
    }) => Volume(
      measuredI: loudness,
      measuredTp: peak,
      measuredLra: range,
      measuredThreshold: threshold,
      targetOffset: offset,
      targetI: -16,
      targetTp: -1.5,
    );

    Map<String, String> staticGainOptions(String filter) {
      expect(filter, startsWith('alimiter='));
      expect(filter, isNot(contains(',')), reason: 'no extra gain stage');
      return {
        for (final option in filter.substring('alimiter='.length).split(':'))
          option.split('=').first: option.split('=').last,
      };
    }

    test('a reachable target applies the requested fixed gain', () {
      final filter = AudioNormalization.parse(
        measurement(offset: 3.25),
        AudioNormalization.loudnorm.param,
        targetI: -16,
      );
      final options = staticGainOptions(filter);
      // -16 - (-21) = 5 dB; server target_offset must not change it.
      expect(double.parse(options['level_in']!), closeTo(1.77827941, 1e-8));
      expect(double.parse(options['limit']!), closeTo(0.84139514, 1e-8));
      expect(options['level'], '0');
      expect(options['latency'], '1');
    });

    for (final target in [-12, -8]) {
      test('target $target LUFS stops at the available peak headroom', () {
        final options = staticGainOptions(
          AudioNormalization.parse(
            measurement(),
            AudioNormalization.loudnorm.param,
            targetI: target,
          ),
        );
        // Desired gain is 9 or 13 dB. Both stop at -1.5 - (-9) - 0.3 = 7.2 dB.
        final gain = double.parse(options['level_in']!);
        expect(gain, closeTo(2.29086765, 1e-8));
        expect(gain * 0.35481339, lessThan(double.parse(options['limit']!)));
      });
    }

    test('high targets still rise with enough headroom', () {
      for (final (target, gain) in [(-12, 1.0), (-8, 1.58489319)]) {
        final options = staticGainOptions(
          AudioNormalization.parse(
            measurement(loudness: -12, peak: -6),
            AudioNormalization.loudnorm.param,
            targetI: target,
          ),
        );
        expect(double.parse(options['level_in']!), closeTo(gain, 1e-8));
      }
    });

    test('zero LRA or sentinel threshold cannot force dynamic loudnorm', () {
      final options = staticGainOptions(
        AudioNormalization.parse(
          measurement(peak: 0, range: 0, threshold: -70),
          AudioNormalization.loudnorm.param,
          targetI: -8,
        ),
      );
      expect(double.parse(options['level_in']!), closeTo(0.81283052, 1e-8));
    });

    test('a custom ceiling is applied to the fixed gain', () {
      final options = staticGainOptions(
        AudioNormalization.parse(
          measurement(),
          'loudnorm=I=-8:TP=-3',
        ),
      );
      expect(double.parse(options['level_in']!), closeTo(1.92752491, 1e-8));
      expect(double.parse(options['limit']!), closeTo(0.70794578, 1e-8));
    });

    test('explicitly dynamic custom loudnorm still takes the target', () {
      final filter = AudioNormalization.parse(
        measurement(),
        'loudnorm=I=-16:linear=false:TP=-2',
        targetI: -8,
      );
      expect(filter, 'loudnorm=I=-8:linear=false:TP=-2');
    });

    test('unusable measurements use the configured fallback', () async {
      await GStorage.setting.put(SettingBoxKey.fallbackNormalization, '1');
      addTearDown(
        () => GStorage.setting.put(SettingBoxKey.fallbackNormalization, '0'),
      );
      for (final volume in [
        measurement(loudness: 0),
        measurement(peak: double.nan),
        measurement(peak: double.negativeInfinity),
      ]) {
        expect(
          AudioNormalization.parse(
            volume,
            AudioNormalization.loudnorm.param,
            targetI: -8,
          ),
          AudioNormalization.dynaudnorm.param,
        );
      }
    });

    test('disabled fallback removes loudnorm without a dangling separator', () {
      const other = 'equalizer=f=1000:g=1';
      final loudnorm = AudioNormalization.loudnorm.param;
      for (final chain in ['$loudnorm,$other', '$other,$loudnorm']) {
        expect(AudioNormalization.parse(null, chain, targetI: -8), other);
      }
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
