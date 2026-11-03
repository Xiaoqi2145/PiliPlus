import 'package:PiliPlus/common/widgets/scroll_physics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('tabBarView follows its TabController during animateTo', (
    tester,
  ) async {
    final controller = TabController(length: 2, vsync: const TestVSync());
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: tabBarView(
            controller: controller,
            children: const [
              Center(child: Text('first')),
              Center(child: Text('second')),
            ],
          ),
        ),
      ),
    );

    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsNothing);

    controller.animateTo(1);
    await tester.pumpAndSettle();

    expect(controller.index, 1);
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
  });
}
