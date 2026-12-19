import 'dart:io';

import 'package:PiliPlus/common/widgets/desktop_title_bar.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory temp;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('pili_frame');
    Hive.init(temp.path);
    GStorage.setting = await Hive.openBox('setting');
  });
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  testWidgets('标题栏适配窄窗、最大化和小窗切换，保留导航状态', (tester) async {
    final desktop = WindowController.instance;
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        builder: (_, child) => DesktopFrame(child: child!),
        home: Builder(
          builder: (context) =>
              Text('height=${MediaQuery.sizeOf(context).height}'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PiliPlus'), findsOneWidget);
    expect(find.byIcon(Icons.search_rounded), findsNothing);
    expect(find.text('height=566.0'), findsOneWidget);
    final navigator = key.currentState!;
    desktop.maximized.value = true;
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpAndSettle();
    expect(find.text('PiliPlus'), findsOneWidget);
    if (!Platform.isMacOS) {
      expect(find.byIcon(Icons.filter_none), findsOneWidget);
    }
    desktop.pip = true;
    await tester.pumpAndSettle();
    expect(find.text('PiliPlus'), findsNothing);
    expect(find.text('height=600.0'), findsOneWidget);
    desktop.pip = false;
    await tester.pumpAndSettle();
    expect(find.text('height=566.0'), findsOneWidget);
    expect(key.currentState, same(navigator));
  });
}
