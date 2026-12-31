import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:flutter/widgets.dart';

/// Cover loading uses the actual grid children and their existing image cache.
/// Pagination runs ahead of that cache, independently of itemBuilder order.
class RcmdViewport extends StatefulWidget {
  const RcmdViewport({
    super.key,
    required this.controller,
    required this.grid,
    required this.items,
    required this.onLoadMore,
    required this.sliver,
  });

  final ScrollController controller;
  final SliverGridDelegateWithExtentAndRatio grid;
  final List? items;
  final Future<void> Function()? onLoadMore;
  final Widget sliver;

  @override
  State<RcmdViewport> createState() => _RcmdViewportState();
}

class _RcmdViewportState extends State<RcmdViewport> {
  static const _bottomPadding = 100.0;
  bool _scheduled = false;
  bool _visible = false;
  int _automaticPages = 0;
  int? _requestedLength;
  double _threshold = 0;
  Size? _size;
  final _retryDelay = Stopwatch();

  @override
  void didUpdateWidget(RcmdViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.items, widget.items) ||
        (oldWidget.onLoadMore == null) != (widget.onLoadMore == null)) {
      _reset();
    }
  }

  void _reset() {
    _requestedLength = null;
    _automaticPages = 0;
  }

  bool _onScroll(ScrollNotification event) {
    if (event.depth != 0 || widget.onLoadMore == null) return false;
    if ((event is ScrollUpdateNotification && (event.scrollDelta ?? 0) > 0) ||
        (event is OverscrollNotification && event.overscroll > 0)) {
      _automaticPages = 0;
      if (_retryDelay.elapsed >= const Duration(seconds: 2)) {
        _requestedLength = null;
      }
      if (event.metrics.extentAfter <= _threshold) _schedule();
    }
    return false;
  }

  void _schedule() {
    if (_scheduled ||
        !_visible ||
        widget.items?.isNotEmpty != true ||
        widget.onLoadMore == null) {
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted ||
          !widget.controller.hasClients ||
          widget.onLoadMore == null ||
          widget.items?.isNotEmpty != true ||
          !_visible) {
        return;
      }
      final position = widget.controller.position;
      if (!position.hasContentDimensions ||
          position.pixels < 0 ||
          position.extentAfter > _threshold ||
          _requestedLength == widget.items!.length ||
          _automaticPages >= 2) {
        return;
      }
      // Filtering may leave very short pages. Bound automatic fills until
      // the next forward scroll, and never retry failures on rebuild alone.
      _requestedLength = widget.items!.length;
      _automaticPages++;
      _retryDelay
        ..reset()
        ..start();
      widget.onLoadMore!();
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _visible =
          TickerMode.valuesOf(context).enabled &&
          ModalRoute.isCurrentOf(context) != false;
      ScrollCacheExtent? cache;
      if (widget.onLoadMore != null && constraints.maxWidth > 0) {
        if (_size != constraints.biggest) {
          _size = constraints.biggest;
          _reset();
        }
        final layout = widget.grid.layoutForWidth(constraints.maxWidth);
        final stride = layout.mainAxisStride;
        // Prebuild two rows, reducing to one on very dense desktop grids.
        final rows = layout.crossAxisCount > 8 ? 1 : 2;
        cache = ScrollCacheExtent.pixels(stride * rows);
        _threshold = _bottomPadding + stride * (rows + 2);
        _schedule();
      }
      return NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: CustomScrollView(
          controller: widget.controller,
          scrollCacheExtent: cache,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.only(
                top: Style.cardSpace,
                bottom: _bottomPadding,
              ),
              sliver: widget.sliver,
            ),
          ],
        ),
      );
    },
  );
}
