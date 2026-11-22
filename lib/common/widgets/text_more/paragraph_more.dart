import 'dart:math' as math;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        Color,
        HitTestEntry,
        Offset,
        PaintingContext,
        RenderBox,
        RenderObjectWithChildMixin,
        RenderParagraph,
        RenderProxyBoxMixin,
        Size,
        TextPainter,
        TextSpan,
        TextStyle,
        VoidCallback;

class RenderParagraphMore extends RenderBox
    with
        RenderObjectWithChildMixin<RenderParagraph>,
        RenderProxyBoxMixin<RenderParagraph> {
  RenderParagraphMore(this._primary, this._onShowMore);

  Color _primary;
  set primary(Color value) {
    if (_primary != value) {
      _primary = value;
      markNeedsLayout();
    }
  }

  VoidCallback? _onShowMore;
  set onShowMore(VoidCallback? value) {
    _onShowMore = value;
    _tapGestureRecognizer?.onTap = value;
  }

  TapGestureRecognizer? _tapGestureRecognizer;
  final TextPainter _morePainter = TextPainter();
  bool _showsMore = false;

  Offset get _moreOffset => Offset(0, size.height - _morePainter.height);

  @override
  void performLayout() {
    super.performLayout();
    final paragraph = child!;

    // The laid-out paragraph includes the dimensions of its inline widgets.
    _showsMore = paragraph.maxLines != null && paragraph.didExceedMaxLines;
    if (!_showsMore) {
      return;
    }

    _tapGestureRecognizer ??= TapGestureRecognizer()..onTap = _onShowMore;
    _morePainter
      ..text = TextSpan(
        style: (paragraph.text.style ?? const TextStyle()).copyWith(
          color: _primary,
        ),
        text: '查看更多',
        recognizer: _tapGestureRecognizer,
      )
      ..textDirection = paragraph.textDirection
      ..textScaler = paragraph.textScaler
      ..locale = paragraph.locale
      ..layout(maxWidth: constraints.maxWidth);
    size = constraints.constrain(
      Size(
        math.max(size.width, _morePainter.width),
        size.height + _morePainter.height,
      ),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (_showsMore) {
      _morePainter.paint(context.canvas, offset + _moreOffset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_showsMore &&
        _onShowMore != null &&
        (_moreOffset & _morePainter.size).contains(position)) {
      result.add(HitTestEntry(_morePainter.text as TextSpan));
      return true;
    }
    return super.hitTestChildren(result, position: position);
  }

  @override
  void dispose() {
    _tapGestureRecognizer?.dispose();
    _morePainter.dispose();
    super.dispose();
  }
}
