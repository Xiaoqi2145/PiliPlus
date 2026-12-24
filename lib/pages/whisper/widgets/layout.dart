import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart'
    show RichTextItem;
import 'package:PiliPlus/pages/whisper_detail/view.dart';
import 'package:material_ui/material_ui.dart';

class WhisperSelection extends InheritedWidget {
  const WhisperSelection({
    super.key,
    required super.child,
    required this.current,
    required this.open,
    required this.removed,
  });

  final int? current;
  final ValueChanged<Map<String, dynamic>>? open;
  final ValueChanged<int> removed;

  static WhisperSelection? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WhisperSelection>();

  @override
  bool updateShouldNotify(WhisperSelection oldWidget) =>
      current != oldWidget.current ||
      (open == null) != (oldWidget.open == null);
}

class WhisperLayout extends StatefulWidget {
  const WhisperLayout({super.key, required this.child});
  final Widget child;

  @override
  State<WhisperLayout> createState() => _WhisperLayoutState();
}

class _WhisperLayoutState extends State<WhisperLayout> {
  Map<String, dynamic>? _peer;
  final _drafts = <int, List<RichTextItem>>{};
  int? _discardDraft;
  int? get _id => _peer?['talkerId'];

  void _open(Map<String, dynamic> peer) {
    if (_id != peer['talkerId']) setState(() => _peer = peer);
  }

  void _close() => setState(() => _peer = null);

  void _removed(int id) {
    if (!mounted) return;
    _drafts.remove(id);
    if (_id == id) {
      _discardDraft = id;
      _close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = _id;
    return WhisperPanes(
      current: id,
      open: _open,
      removed: _removed,
      close: _close,
      list: widget.child,
      detail: id == null
          ? null
          : WhisperDetailPage(
              key: ValueKey(id),
              peer: _peer,
              closePane: _close,
              items: _drafts[id],
              onSave: (items) {
                if (_discardDraft == id) {
                  _discardDraft = null;
                  return;
                }
                if (items.isEmpty) {
                  _drafts.remove(id);
                } else {
                  _drafts[id] = List.of(items);
                }
              },
            ),
    );
  }
}

class WhisperPanes extends StatelessWidget {
  const WhisperPanes({
    super.key,
    required this.current,
    required this.open,
    required this.removed,
    required this.close,
    required this.list,
    required this.detail,
  });
  final int? current;
  final ValueChanged<Map<String, dynamic>> open;
  final ValueChanged<int> removed;
  final VoidCallback close;
  final Widget list;
  final Widget? detail;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final split = width >= 720 && width > constraints.maxHeight;
      final id = current;
      final listWidth = split ? (width * .32).clamp(320.0, 400.0) : width;
      return PopScope(
        canPop: id == null,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && id != null) close();
        },
        child: Row(
          children: [
            Offstage(
              offstage: !split && id != null,
              child: SizedBox(
                width: listWidth,
                child: WhisperSelection(
                  current: id,
                  open: split ? open : null,
                  removed: removed,
                  child: list,
                ),
              ),
            ),
            SizedBox(
              width: split ? 1 : 0,
              child: split ? const VerticalDivider(width: 1) : null,
            ),
            if (split || id != null)
              Expanded(
                child: id == null
                    ? Material(
                        child: Center(
                          child: Text(
                            '选择一个会话',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      )
                    : detail!,
              ),
          ],
        ),
      );
    },
  );
}
