import 'package:PiliPlus/common/widgets/text_more/paragraph_more.dart';
import 'package:material_ui/material_ui.dart';

class RichTextMore extends SingleChildRenderObjectWidget {
  const RichTextMore({
    super.key,
    required RichText child,
    required this.primary,
    this.onShowMore,
  }) : super(child: child);

  final Color primary;
  final VoidCallback? onShowMore;

  @override
  RenderParagraphMore createRenderObject(BuildContext context) {
    return RenderParagraphMore(primary, onShowMore);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderParagraphMore renderObject,
  ) {
    renderObject
      ..primary = primary
      ..onShowMore = onShowMore;
  }
}
