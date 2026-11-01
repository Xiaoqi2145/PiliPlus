part of 'package:PiliPlus/pages/live_room/superchat/superchat_card.dart';

Widget scMenuBuilder(
  BuildContext context,
  SelectableRegionState state,
) {
  final buttonItems = state.contextMenuButtonItems;
  final selectedText = SelectionText.selectedText;
  if (selectedText != null && selectedText.isNotEmpty) {
    buttonItems
      ..insertOrAdd(
        3,
        ContextMenuButtonItem(
          label: '视频',
          onPressed: () {
            state.onMenuPressed(
              (text) => PiliScheme.videoPush(null, text),
              content: () => selectedText,
            );
          },
        ),
      )
      ..insertOrAdd(
        4,
        ContextMenuButtonItem(
          label: '搜索',
          onPressed: () {
            state.onMenuPressed(
              (text) => Get.toNamed(
                '/searchResult',
                parameters: {'keyword': text},
              ),
              content: () => selectedText,
            );
          },
        ),
      );
  }
  return AdaptiveTextSelectionToolbar.buttonItems(
    buttonItems: buttonItems,
    anchors: state.contextMenuAnchors,
  );
}
