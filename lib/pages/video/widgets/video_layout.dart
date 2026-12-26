/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

// ignore_for_file: library_private_types_in_public_api

import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderObjectVisitor;
import 'package:flutter/widgets.dart';

enum _VideoType { appBar, player, body, intro }

class VideoLayout
    extends SlottedMultiChildRenderObjectWidget<_VideoType, RenderBox> {
  const VideoLayout({
    super.key,
    required this.layoutType,

    required this.appBar,
    required this.player,
    required this.body,
    required this.intro,

    required this.padding,
    required this.isVertical,
    required this.isPortrait,
    required this.isFullScreen,
  });

  final VideoLayoutType layoutType;

  final Widget? appBar;
  final Widget player;
  final Widget body;
  final Widget? intro;

  final EdgeInsets padding;
  final bool isVertical;
  final bool isPortrait;
  final bool isFullScreen;

  @override
  Iterable<_VideoType> get slots => _VideoType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .appBar => appBar,
    .player => player,
    .body => body,
    .intro => intro,
  };

  @override
  _RenderVideoLayout createRenderObject(BuildContext context) {
    return _RenderVideoLayout(
      layoutType: layoutType,
      padding: padding,
      isVertical: isVertical,
      isPortrait: isPortrait,
      isFullScreen: isFullScreen,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVideoLayout renderObject,
  ) {
    renderObject
      ..layoutType = layoutType
      ..padding = padding
      ..isVertical = isVertical
      ..isPortrait = isPortrait
      ..isFullScreen = isFullScreen;
  }
}

class _RenderVideoLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_VideoType, RenderBox> {
  RenderBox? get appBar => childForSlot(.appBar);
  RenderBox get player => childForSlot(.player)!;
  RenderBox get body => childForSlot(.body)!;
  RenderBox? get intro => childForSlot(.intro);

  _RenderVideoLayout({
    required this._layoutType,
    required this._padding,
    required this._isVertical,
    required this._isPortrait,
    required this._isFullScreen,
  });

  VideoLayoutType _layoutType;
  set layoutType(VideoLayoutType value) {
    if (_layoutType == value) return;
    _layoutType = value;
    markNeedsLayout();
  }

  EdgeInsets _padding;
  EdgeInsets get padding => _padding;
  set padding(EdgeInsets value) {
    if (_padding == value) return;
    _padding = value;
    markNeedsLayout();
  }

  bool _isVertical;
  bool get isVertical => _isVertical;
  set isVertical(bool value) {
    if (_isVertical == value) return;
    _isVertical = value;
    markNeedsLayout();
  }

  bool _isPortrait;
  bool get isPortrait => _isPortrait;
  set isPortrait(bool value) {
    if (_isPortrait == value) return;
    _isPortrait = value;
    markNeedsLayout();
  }

  bool _isFullScreen;
  bool get isFullScreen => _isFullScreen;
  set isFullScreen(bool value) {
    if (_isFullScreen == value) return;
    _isFullScreen = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;

    final top = appBar == null || isFullScreen
        ? 0.0
        : math.min(padding.top, maxHeight);
    if (appBar case final bar?) {
      bar.layout(BoxConstraints.tightFor(width: maxWidth, height: top));
      setOffset(bar, .zero);
    }
    if (isFullScreen) {
      player.layout(BoxConstraints.tight(size));
      setOffset(player, .zero);
      return;
    }

    final width = math.max(0.0, maxWidth - padding.horizontal);
    final height = maxHeight - top;
    final usableHeight = math.max(0.0, height - padding.bottom);
    final vertical = _layoutType == .HLV || _layoutType == .SV;
    final playerWidth = vertical
        ? math.min(width / 2, usableHeight / Style.aspectRatio16x9)
        : math.min(
            landscapePlayerWidth(width),
            usableHeight * Style.aspectRatio16x9,
          );
    final playerHeight = vertical
        ? playerWidth * Style.aspectRatio16x9
        : playerWidth / Style.aspectRatio16x9;
    final leftPanel = _layoutType == .HLV ? (width - playerWidth) / 2 : 0.0;
    player.layout(
      BoxConstraints.tightFor(width: playerWidth, height: playerHeight),
    );
    setOffset(player, Offset(padding.left + leftPanel, top));

    if (intro case final panel?) {
      final beside = _layoutType == .HLV;
      final y = beside ? 0.0 : playerHeight;
      panel.layout(
        BoxConstraints.tightFor(
          width: beside ? leftPanel : playerWidth,
          height: math.max(0.0, height - y),
        ),
      );
      setOffset(panel, Offset(padding.left, top + y));
    }
    body.layout(
      BoxConstraints.tightFor(
        width: width - leftPanel - playerWidth,
        height: height,
      ),
    );
    setOffset(body, Offset(padding.left + leftPanel + playerWidth, top));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(player);
    doPaint(appBar);
    if (!_isFullScreen) {
      doPaint(body);
      doPaint(intro);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_isFullScreen) {
      return onHitTest(player, result, position: position);
    } else {
      for (final child in children) {
        final isHit = onHitTest(child, result, position: position);
        if (isHit) return true;
      }
    }
    return false;
  }

  @override
  void visitChildren(RenderObjectVisitor visitor) {
    if (_isFullScreen) {
      visitor(player);
      final appBar = this.appBar;
      if (appBar != null) visitor(appBar);
    } else {
      children.forEach(visitor);
    }
  }
}
