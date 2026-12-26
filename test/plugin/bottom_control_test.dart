import 'package:PiliPlus/plugin/pl_player/models/bottom_control_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<BottomControlType> controls(
    double width, {
    bool fullscreen = false,
    bool pip = false,
    bool local = false,
  }) => rightBottomControls(
    playerWidth: width,
    isFullScreen: fullscreen,
    isDesktopPip: pip,
    isFileSource: local,
    showDmChart: false,
    isAnim: false,
    showViewPoints: false,
    anySeason: false,
  );

  const expanded = [BottomControlType.fit, BottomControlType.qa];
  test(
    'windowed controls follow the inclusive 500 logical pixel threshold',
    () {
      expect(controls(499.9), [
        BottomControlType.aiTranslate,
        BottomControlType.subtitle,
        BottomControlType.speed,
        BottomControlType.fullscreen,
      ]);
      expect(controls(500), containsAllInOrder(expanded));
      expect(controls(1280), containsAllInOrder(expanded));
    },
  );
  test('fullscreen and desktop PiP keep controls at narrow widths', () {
    expect(controls(320, fullscreen: true), containsAllInOrder(expanded));
    final pip = controls(320, pip: true);
    expect(pip, containsAllInOrder(expanded));
    expect(pip, isNot(contains(BottomControlType.fullscreen)));
  });
  test('local files support fit without online quality selection', () {
    final local = controls(800, local: true);
    expect(local, contains(BottomControlType.fit));
    expect(local, isNot(contains(BottomControlType.qa)));
  });
}
