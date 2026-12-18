import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

abstract final class WindowsWheel {
  static final _targets = Expando<double>();

  // Register before Scrollable's own wheel listener. An additional signal
  // listener inside the viewport (e.g. volume or zoom) keeps precedence.
  static void register(PointerScrollEvent event, HitTestResult result) {
    if (event.kind != PointerDeviceKind.mouse ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations) {
      return;
    }
    var listeners = 0;
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderPointerListener && target.onPointerSignal != null) {
        if (++listeners > 1) return;
      }
      if (target is! RenderMetaData || target.metaData is! ScrollableState) {
        continue;
      }
      if (listeners != 1) return;
      listeners = 0;
      final state = target.metaData as ScrollableState;
      final position = state.position;
      final physics = position.physics;
      if (!position.hasContentDimensions ||
          !physics.shouldAcceptUserOffset(position)) {
        continue;
      }
      final modifiers = ScrollConfiguration.of(state.context)
          .pointerAxisModifiers;
      final flip = HardwareKeyboard.instance.logicalKeysPressed.any(
        modifiers.contains,
      );
      final vertical =
          axisDirectionToAxis(position.axisDirection) == Axis.vertical;
      var delta = vertical != flip
          ? event.scrollDelta.dy
          : event.scrollDelta.dx;
      if (axisDirectionIsReversed(position.axisDirection)) delta = -delta;
      if (delta == 0 ||
          (delta > 0 ? position.extentAfter : position.extentBefore) == 0) {
        continue;
      }
      // Coordinated scrolling and page snapping have their own target logic.
      if (position is! ScrollPositionWithSingleContext ||
          state.widget.controller is PageController) {
        return;
      }
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        unawaited(_animate(position, delta));
        event.respond(allowPlatformDefault: false);
      });
      return;
    }
  }

  static Future<void> _animate(ScrollPosition position, double delta) async {
    final current = position.pixels;
    final pending = _targets[position] ?? current;
    // Accumulate quick ticks, but discard momentum immediately on reversal.
    final base = (pending - current) * delta > 0 ? pending : current;
    final target = (base + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (_targets[position] == target) return;
    _targets[position] = target;
    try {
      await position.animateTo(
        target,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
      );
    } finally {
      if (_targets[position] == target) _targets[position] = null;
    }
  }
}
