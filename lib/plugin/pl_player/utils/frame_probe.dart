import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode, kProfileMode;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

/// 长按倍速实验用的临时探针：记录主线程逐帧耗时。
///
/// 只回答一个问题：按住期间的掉帧是 Flutter 主线程被占住、来不及把新纹理
/// 交给合成器，还是主线程空闲、帧卡在 mpv/音频输出里。实验结束即删除。
class FrameTimingProbe {
  FrameTimingProbe._();

  static final instance = FrameTimingProbe._();

  final bool _enabled = kDebugMode || kProfileMode;
  bool _running = false;
  final _build = <double>[];
  final _total = <double>[];
  final _clock = Stopwatch();

  void start() {
    if (!_enabled || _running) return;
    _running = true;
    _build.clear();
    _total.clear();
    _clock.reset();
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
    ExperimentLog.instance.write('[FrameProbe] start');
  }

  void stop(String reason) {
    if (!_running) return;
    _running = false;
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
    ExperimentLog.instance.write('[FrameProbe] stop reason=$reason ${_summary()}');
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!_running) return;
    for (final t in timings) {
      _build.add(t.buildDuration.inMicroseconds / 1000.0);
      _total.add(t.totalSpan.inMicroseconds / 1000.0);
    }
    if (_clock.elapsedMilliseconds < 1000) return;
    _clock.reset();
    ExperimentLog.instance.write('[FrameProbe] ${_summary()}');
  }

  String _summary() {
    if (_total.isEmpty) return 'noFrames';
    final sorted = _total.toList()..sort();
    double pct(double p) =>
        sorted[(sorted.length * p).floor().clamp(0, sorted.length - 1)];
    final over = _total.where((v) => v > 8.4).length;
    final buildAvg = _build.reduce((a, b) => a + b) / _build.length;
    return 'count=${_total.length} '
        'avg=${(_total.reduce((a, b) => a + b) / _total.length).toStringAsFixed(1)}ms '
        'p50=${pct(0.5).toStringAsFixed(1)} '
        'p95=${pct(0.95).toStringAsFixed(1)} '
        'max=${sorted.last.toStringAsFixed(1)} '
        'over8.4ms=$over buildAvg=${buildAvg.toStringAsFixed(2)}ms';
  }
}

/// 把探针输出逐行追加到应用私有目录，实验后用 `adb shell run-as` 取回。
///
/// 这台小米平板的系统日志里没有 `flutter` 标签，`debugPrint` 输出到不了任何
/// 可读位置，所以实验数据只能写文件。
class ExperimentLog {
  ExperimentLog._();

  static final instance = ExperimentLog._();

  File? _file;

  void attach(File file) => _file = file;

  void write(String line) {
    final file = _file;
    if (file == null) return;
    final stamp = DateTime.now().toIso8601String().substring(11, 23);
    try {
      file.writeAsStringSync('$stamp $line\n', mode: FileMode.append);
    } catch (_) {}
  }
}
