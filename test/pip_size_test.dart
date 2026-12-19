import 'dart:io';
import 'dart:ui' show Size;

import 'package:PiliPlus/services/pip_transition_coordinator.dart';
import 'package:PiliPlus/utils/desktop/pip_layout.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:nativeapi/nativeapi.dart' show Rectangle;

void main() {
  const anchor = Rectangle(x: 1100, y: 650, width: 400, height: 300);
  const area = Rectangle(x: 0, y: 0, width: 1280, height: 720);
  Rectangle restore(double aspect, Object? saved) => desktopPipLayout(
    anchor: anchor,
    workArea: area,
    aspect: aspect,
    savedLongSide: saved,
  ).bounds;

  test('桌面小窗恢复长边，按新片源比例适配并移回工作区', () {
    expect(
      restore(16 / 9, 640),
      const Rectangle(x: 640, y: 360, width: 640, height: 360),
    );
    expect(restore(4 / 3, 640).height, 480);
    expect(restore(9 / 16, 640).width, 360);
    expect(restore(9 / 16, 1200).height, 720);
    expect(restore(16 / 9, 1).height, closeTo(160, 1e-8));
    for (final saved in [null, -1, double.nan, 'bad']) {
      expect(restore(16 / 9, saved).height, closeTo(280, 1e-8));
    }
  });

  test('副屏负坐标与小工作区', () {
    const left = Rectangle(x: -400, y: 0, width: 400, height: 200);
    final layout = desktopPipLayout(
      anchor: anchor,
      workArea: left,
      aspect: 3,
      savedLongSide: 900,
    );
    expect(layout.bounds.x, -400);
    expect(layout.minimum.width, 400);
    expect(layout.bounds.width, 400);
  });

  test('应用内小窗从磁盘恢复，临时缩小不覆盖偏好，快速退出保存最后尺寸', () async {
    final dir = await Directory.systemTemp.createTemp('pip_size_');
    Hive.init(dir.path);
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    final box = await Hive.openBox('setting');
    const key = SettingBoxKey.overlayPipLongSide;
    await box.put(key, 420.0);
    await box.close();
    GStorage.setting = await Hive.openBox('setting');
    double length(Size screen) =>
        PipWindowMemory.scaleFor(screen, isVertical: false) *
        PipWindowMemory.basePipLong(screen);
    expect(length(const Size(1200, 900)), 420);
    expect(length(const Size(500, 400)), 380);
    expect(length(const Size(1000, 700)), 420);
    PipWindowMemory.remember(480);
    PipWindowMemory.remember(510);
    PipWindowMemory.flush();
    await GStorage.setting.close();
    expect((await Hive.openBox('setting')).get(key), 510);
  });
}
