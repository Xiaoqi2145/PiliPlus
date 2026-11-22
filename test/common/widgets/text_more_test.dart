import 'package:PiliPlus/common/widgets/text_more/rich_text_more.dart';
import 'package:PiliPlus/common/widgets/text_more/text_more.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('show more uses the space taken by inline comment widgets', (
    tester,
  ) async {
    var expanded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 120,
                child: TextMore.rich(
                  const TextSpan(
                    children: [
                      WidgetSpan(child: SizedBox(width: 100, height: 14)),
                      TextSpan(text: ' hi'),
                    ],
                  ),
                  style: const TextStyle(fontSize: 14),
                  maxLines: expanded ? null : 1,
                  primary: Colors.blue,
                  onShowMore: () => setState(() => expanded = true),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final text = find.byType(RichTextMore);
    expect(
      tester.renderObject(text),
      paintsExactlyCountTimes(#drawParagraph, 2),
    );
    await tester.tapAt(tester.getBottomLeft(text) + const Offset(10, -5));
    await tester.pump();

    expect(expanded, isTrue);
    expect(
      tester.renderObject(text),
      paintsExactlyCountTimes(#drawParagraph, 1),
    );
  });

  testWidgets('expanded comments keep links tappable across collapse cycles', (
    tester,
  ) async {
    var expanded = false;
    var linkTaps = 0;
    final recognizer = TapGestureRecognizer()..onTap = () => linkTaps++;
    addTearDown(recognizer.dispose);
    late void Function(bool) setExpanded;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setExpanded = (value) => setState(() => expanded = value);
              return Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 200,
                  child: TextMore.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: 'Link ', recognizer: recognizer),
                        TextSpan(text: 'This is a long comment. ' * 6),
                      ],
                    ),
                    style: const TextStyle(fontSize: 14),
                    maxLines: expanded ? null : 1,
                    primary: Colors.blue,
                    onShowMore: expanded ? null : () => setExpanded(true),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    final text = find.byType(RichTextMore);
    for (var cycle = 0; cycle < 2; cycle++) {
      await tester.tapAt(tester.getBottomLeft(text) + const Offset(10, -5));
      await tester.pump();
      expect(expanded, isTrue);

      await tester.tapAt(tester.getTopLeft(text) + const Offset(10, 5));
      expect(tester.takeException(), isNull);
      expect(linkTaps, cycle + 1);

      setExpanded(false);
      await tester.pump();
    }
  });
}
