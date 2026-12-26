import 'package:PiliPlus/pages/video/widgets/video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_builder.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const player = ValueKey('player');
const body = ValueKey('body');
const intro = ValueKey('intro');

void main() {
  late VideoLayoutConstraints info;
  Future<void> layout(
    WidgetTester t,
    Size size, {
    bool vertical = false,
    bool horizontal = true,
    bool fullscreen = false,
    EdgeInsets padding = EdgeInsets.zero,
  }) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      VideoLayoutBuilder(
        theme: fullscreen ? 2 : 1,
        horizontalScreen: horizontal,
        isVertical: vertical,
        padding: padding,
        builder: (_, constraints) {
          info = constraints;
          if (info.layoutType == .V) return const SizedBox();
          return VideoLayout(
            layoutType: info.layoutType,
            appBar: const SizedBox(),
            player: const SizedBox(key: player),
            body: const SizedBox(key: body),
            intro: info.layoutType.introInTabs
                ? null
                : const SizedBox(key: intro),
            padding: padding,
            isVertical: vertical,
            isPortrait: false,
            isFullScreen: fullscreen,
          );
        },
      ),
    );
    expect(t.takeException(), isNull);
  }

  testWidgets('wide windows move intro into tabs without negative heights', (
    t,
  ) async {
    for (final size in [const Size(1440, 540), const Size(1920, 800)]) {
      await layout(t, size);
      expect(info.layoutType, VideoLayoutType.SH);
      expect(find.byKey(intro), findsNothing);
      final video = t.getRect(find.byKey(player));
      final panel = t.getRect(find.byKey(body));
      expect(video.bottom, closeTo(size.height, .001));
      expect(video.right, panel.left);
      expect(panel.right, size.width);
    }
  });
  testWidgets(
    'vertical expansion changes on the same window and respects insets',
    (t) async {
      const size = Size(1280, 720);
      const padding = EdgeInsets.fromLTRB(10, 20, 10, 12);
      await layout(t, size, padding: padding);
      expect(info.layoutType, VideoLayoutType.HLH);
      expect(
        t.getRect(find.byKey(intro)).top,
        t.getRect(find.byKey(player)).bottom,
      );
      await layout(t, size, vertical: true, padding: padding);
      expect(info.layoutType, VideoLayoutType.HLV);
      final video = t.getRect(find.byKey(player));
      expect(video.width / video.height, closeTo(9 / 16, .0001));
      expect(video.top, 20);
      expect(video.bottom, 708);
      expect(t.getRect(find.byKey(intro)).right, video.left);
      expect(t.getRect(find.byKey(body)).left, video.right);
      await layout(t, size, padding: padding);
      expect(info.layoutType, VideoLayoutType.HLH);
    },
  );
  testWidgets('small landscape uses two columns for vertical playback', (
    t,
  ) async {
    await layout(t, const Size(720, 480), vertical: true);
    expect(info.layoutType, VideoLayoutType.SV);
    expect(t.getSize(find.byKey(player)), const Size(270, 480));
  });
  testWidgets(
    'single column still reports physical orientation after rotation',
    (t) async {
      await layout(t, const Size(400, 800), horizontal: false);
      expect(info.isWindowPortrait, isTrue);
      await layout(t, const Size(800, 400), horizontal: false);
      expect(info.layoutType, VideoLayoutType.V);
      expect(info.isWindowPortrait, isFalse);
      await layout(t, const Size(800, 400));
      expect(info.layoutType, isNot(VideoLayoutType.V));
    },
  );
  testWidgets('width grows continuously across sidebar breakpoints', (t) async {
    double previous = 0;
    for (final width in [700, 719, 720, 721, 778, 900, 1181, 1280]) {
      await layout(t, Size(width.toDouble(), 480));
      final current = t.getSize(find.byKey(player)).width;
      expect(current, greaterThanOrEqualTo(previous));
      if (width == 720) expect(current - previous, lessThanOrEqualTo(1));
      previous = current;
    }
  });
  testWidgets(
    'resizing moves the intro out of and back into the player column',
    (t) async {
      await layout(t, const Size(1280, 720));
      expect(find.byKey(intro), findsOneWidget);
      await layout(t, const Size(1280, 480));
      expect(info.layoutType.introInTabs, isTrue);
      expect(find.byKey(intro), findsNothing);
      await layout(t, const Size(1280, 720));
      expect(t.getSize(find.byKey(intro)).height, greaterThan(0));
    },
  );
  testWidgets('fullscreen ignores sidebars and safe insets', (t) async {
    const size = Size(1440, 540);
    await layout(
      t,
      size,
      vertical: true,
      fullscreen: true,
      padding: const EdgeInsets.all(20),
    );
    expect(t.getRect(find.byKey(player)), Offset.zero & size);
    await layout(t, size, vertical: true, padding: const EdgeInsets.all(20));
    expect(t.getRect(find.byKey(player)).height, 500);
    expect(
      t.getRect(find.byKey(intro)).width,
      t.getRect(find.byKey(body)).width,
    );
  });
}
