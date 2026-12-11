import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:PiliPlus/models/video/play/url.dart' show Volume;
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:media_kit/media_kit.dart' show Player;

enum AudioNormalization {
  disable('禁用'),
  // ref https://github.com/KRTirtho/spotube/commit/da10ab2e291d4ba4d3082b9a6ae535639fb8f1b7
  dynaudnorm('预设 dynaudnorm', 'dynaudnorm=g=5:f=250:r=0.9:p=0.5'),
  loudnorm('预设 loudnorm', 'loudnorm=I=-16:LRA=11:TP=-1.5'),
  custom('自定义参数'),
  ;

  final String title;
  final String param;
  const AudioNormalization(this.title, [this.param = '']);

  /// 目标响度可调范围（LUFS），对应 FFmpeg loudnorm 的 I 参数。
  static const double minTargetI = -20;
  static const double maxTargetI = -8;

  /// 默认目标响度，与 [loudnorm] 预设里的 I=-16 保持一致。
  static const double defaultTargetI = -16;

  /// 把任意输入收敛到 [minTargetI]~[maxTargetI]；非法值回落到默认值。
  static double clampTargetI(num? value) {
    if (value == null || !value.isFinite) return defaultTargetI;
    return value.toDouble().clamp(minTargetI, maxTargetI);
  }

  /// 展示用文本：整数不带小数点，半档显示一位小数。
  static String formatTargetI(num? value) {
    final target = clampTargetI(value);
    return target == target.roundToDouble()
        ? target.toStringAsFixed(0)
        : target.toStringAsFixed(1);
  }

  static String getTitleFromConfig(String config) => switch (config) {
    '0' => disable.title,
    '1' => dynaudnorm.title,
    '2' => loudnorm.title,
    _ => config,
  };

  static String getParamFromConfig(String config) => switch (config) {
    '0' => disable.param,
    '1' => dynaudnorm.param,
    '2' => loudnorm.param,
    _ => config,
  };

  static final loudnormRegExp = RegExp('loudnorm=([^,]+)');
  static final _dynamicLoudnorm = RegExp(
    r'(?:^|:)linear=(?:0|false|no|off)(?=:|$)',
    caseSensitive: false,
  );
  static const _peakHeadroomDb = 0.3;

  /// [targetI] 是用户设定的目标响度（LUFS），只对 loudnorm 生效；
  /// 回退参数不是 loudnorm（例如 dynaudnorm 或禁用）时保持原样。
  static String parse(
    Volume? volume,
    String param, {
    num? targetI,
  }) {
    final match = loudnormRegExp.firstMatch(param);
    if (match == null) return param;

    final i = targetI == null ? null : clampTargetI(targetI);
    final raw = match.group(1)!;
    if (_dynamicLoudnorm.hasMatch(raw)) {
      return i == null
          ? param
          : param.replaceRange(
              match.start,
              match.end,
              'loudnorm=${_withTargetI(raw, i)}',
            );
    }
    if (volume != null && volume.hasLoudnessMeasurement) {
      final config = _parseParam(raw);
      final filter = _measuredGain(volume, config, i);
      if (filter != null) {
        return param.replaceRange(match.start, match.end, filter);
      }
    }

    var fallback = getParamFromConfig(Pref.fallbackNormalization);
    if (i != null) {
      fallback = fallback.replaceFirstMapped(
        loudnormRegExp,
        (fb) => 'loudnorm=${_withTargetI(fb.group(1)!, i)}',
      );
    }
    var start = match.start;
    var end = match.end;
    if (fallback.isEmpty) {
      // 移除 loudnorm 时也删掉一个相邻的逗号，避免留下空滤镜。
      if (start > 0 && param[start - 1] == ',') {
        start--;
      } else if (end < param.length && param[end] == ',') {
        end++;
      }
    }
    return param.replaceRange(start, end, fallback);
  }

  static String? _measuredGain(
    Volume volume,
    Map<String, num> config,
    double? targetI,
  ) {
    final i = targetI ?? (config['i'] ?? volume.targetI).toDouble();
    if (!i.isFinite || i < -70 || i > -5) return null;
    final configuredTp = config['tp'] ?? volume.targetTp;
    if (!configuredTp.isFinite) return null;
    final tp = configuredTp.clamp(-9.0, 0.0);
    final peakBudget = tp - _peakHeadroomDb - volume.measuredTp;
    final gainDb = math.min(i - volume.measuredI, peakBudget);
    final gain = math.min(math.pow(10, gainDb / 20), 64);
    // Android 的精简 FFmpeg 没有 volume；alimiter 在阈值以下只乘固定增益。
    // level=0 关闭自动补偿，latency=1 补偿 lookahead delay。
    if (gain < 1 / 64) return null;
    final limit = math.pow(10, tp / 20);
    return 'alimiter=level_in=${gain.toStringAsFixed(8)}:limit=${limit.toStringAsFixed(8)}:level=0:latency=1';
  }

  /// 解析 loudnorm 的参数串（`I=-16:LRA=11:TP=-1.5`）。
  static Map<String, num> _parseParam(String raw) {
    final config = <String, num>{};
    for (final item in raw.split(':')) {
      final index = item.indexOf('=');
      if (index <= 0) continue;
      final value = num.tryParse(item.substring(index + 1));
      if (value == null) continue;
      config[item.substring(0, index).toLowerCase()] = value;
    }
    return config;
  }

  /// 只替换（或补上）I= 这一项，其它参数原样保留。
  static String _withTargetI(String raw, num targetI) {
    final parts = [
      'I=${formatTargetI(targetI)}',
      ...raw
          .split(':')
          .where((item) => item.split('=').first.toLowerCase() != 'i'),
    ];
    return parts.join(':');
  }
}

mixin AudioNormalizationMixin {
  late final _audioNormalization = Pref.audioNormalization;

  /// Android 与桌面端都支持 `lavfi-complex`（两端的 libmpv 都带 loudnorm），
  /// 是否生效只取决于用户有没有在设置里关掉音量均衡；iOS 的 libmpv 未验证，
  /// 仍然保持与旧版一致的关闭状态。
  late final enableAudioNormalization =
      (Platform.isAndroid || PlatformUtils.isDesktop) &&
      _audioNormalization != '0';

  late final _param = AudioNormalization.getParamFromConfig(
    _audioNormalization,
  );

  /// 目标响度每次建源时重新读取，改设置后下一个视频/下一集即可生效。
  double get _targetI => Pref.audioNormalizationTargetI;

  static const _kNormalizationKey = 'lavfi-complex';

  Map<String, String>? audioFilterExtras(
    Volume? volume, {
    Map<String, String>? map,
  }) {
    if (!enableAudioNormalization) return map;
    var audioNormalization = AudioNormalization.parse(
      volume,
      _param,
      targetI: _targetI,
    );
    if (audioNormalization.isEmpty) return map;
    audioNormalization = '"[aid1] $audioNormalization [ao]"';
    if (map != null) {
      map[_kNormalizationKey] = audioNormalization;
      return map;
    }
    return {_kNormalizationKey: audioNormalization};
  }

  final VolumeGainFilter _volumeGain = VolumeGainFilter();

  /// 播放器重建后新实例没有旧的 af 滤镜链，必须清掉缓存，否则后续音量变更
  /// 会误判"滤镜已安装"而跳过重装，导致 >100% 的增益丢失。
  void resetVolumeFilterCache() => _volumeGain.reset();

  /// [volume] 为线性倍数，1.0 即 100%。
  ///
  /// 桌面音量的所有入口（滚轮、快捷键、拖动手势、静音）统一走这里：mpv 的
  /// volume 恒 <= 100，>100% 的增益放进 alimiter af 滤镜链。取消静音后再
  /// 调低音量也会经由这里清掉残留增益，避免实际响度与界面数值不符。
  Future<void>? setVolumeCapped(Player? player, double volume) {
    assert(volume >= 0);
    if (player == null) return null;
    final next = _volumeGain.apply(volume);
    final af = next.afChange;
    if (af != null) {
      player.setProperty('af', af);
    }
    return player.setVolume(next.playerVolume);
  }
}

/// 把 >100% 音量统一换算成"mpv volume + alimiter af 滤镜"，并缓存上次的
/// 滤镜串，避免拖动音量时反复重建滤镜链。
///
/// mpv 的 volume 属性是三次方曲线（`gain = (volume / 100) ^ 3`），且这层
/// 增益直接乘在 PCM 样值上：200% 就是 8 倍（+18dB），300% 是 27 倍
/// （+28.6dB）。B 站音频峰值本就接近满刻度，放大后越过 0dBFS 被硬削波，
/// 听感就是粗糙、发闷、带毛刺。
///
/// 这里让 mpv 的 volume 恒 <= 100，把 >100% 的增益挪进 af 滤镜链，用
/// alimiter 自身的 level_in 放大、再限幅在 0dBFS 以内。增益按 mpv 原来的
/// 三次方曲线换算，听感响度与旧版一致，只是不再破音。
///
/// 只用 alimiter 是因为 Android 版 media_kit 自带的 libmpv 只编进了
/// alimiter / aresample / equalizer / dynaudnorm / loudnorm 几个音频滤镜，
/// 没有 libavfilter 的 volume 滤镜，用它会导致整条音频链初始化失败（静音）。
class VolumeGainFilter {
  String? _af;

  String? get appliedAf => _af;

  /// 播放器重建后调用：新实例没有旧的 af 链。
  void reset() => _af = null;

  /// 计算一次音量变更需要下发的指令。
  ///
  /// [afChange] 为 null 表示无需改动 af 链，空串表示要清空旧的增益滤镜，
  /// 非空串表示要安装/更新增益滤镜。
  ({double playerVolume, String? afChange}) apply(double linearVolume) {
    final boost = _boostAf(linearVolume);
    if (boost == null) {
      final clear = _af != null ? '' : null;
      _af = null;
      return (playerVolume: linearVolume * 100, afChange: clear);
    }
    final changed = _af != boost;
    _af = boost;
    return (playerVolume: 100.0, afChange: changed ? boost : null);
  }

  /// [volume] > 1.0 时返回防削波的增益滤镜串，否则返回 null。
  ///
  /// level=0 关闭 alimiter 的自动电平；手动增益仍可触发限幅。
  /// 增益按 0.5dB 取整，值未变化时跳过重建滤镜链。
  static String? _boostAf(double volume) {
    if (volume <= 1.0) return null;
    // mpv 的音量是三次方曲线：gain = v^3
    final db = (60 * math.log(volume) / math.ln10 * 2).round() / 2;
    final gain = math.pow(10, db / 20).toDouble();
    // limit 是采样峰值上限，留一点余量以减少采样间过冲。
    final limit = math.pow(10, -1.1 / 20);
    return 'alimiter=level_in=${gain.toStringAsFixed(3)}:limit=${limit.toStringAsFixed(4)}:level=0';
  }
}
