import 'package:PiliPlus/pages/whisper/widgets/layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('横屏私信双栏切换会话，窄窗保留详情及输入，返回恢复列表', (tester) async {
    int? current;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, update) {
            return WhisperPanes(
              current: current,
              open: (args) => update(() => current = args['talkerId']),
              removed: (_) {},
              close: () => update(() => current = null),
              list: Builder(
                builder: (context) {
                  final state = WhisperSelection.of(context)!;
                  return TextButton(
                    onPressed: state.open == null
                        ? null
                        : () => state.open!({'talkerId': 1}),
                    child: const Text('会话'),
                  );
                },
              ),
              detail: current == null
                  ? null
                  : const Material(child: TextField()),
            );
          },
        ),
      ),
    );
    expect(find.text('选择一个会话'), findsOneWidget);
    await tester.tap(find.text('会话'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '草稿');
    expect(find.text('会话'), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(430, 800));
    await tester.pumpAndSettle();
    expect(find.text('会话'), findsNothing);
    expect(find.text('草稿'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('会话'), findsOneWidget);
    expect(current, isNull);
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
  });
}
