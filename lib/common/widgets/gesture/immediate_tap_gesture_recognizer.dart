import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

/// 自行判定双击，避免框架双击识别器延迟单击回调。
///
/// 在第二次按下时取消单击计时，等抬起再确认双击。期间若长按、滑动
/// 赢得手势竞技场或指针被取消，则丢弃候选点击，不切换控制层。
class ImmediateTapGestureRecognizer extends OneSequenceGestureRecognizer {
  ImmediateTapGestureRecognizer({
    super.debugOwner,
    super.supportedDevices,
    super.allowedButtonsFilter = _defaultButtonAcceptBehavior,
    this.singleTapDelay = const Duration(milliseconds: 160),
    this.onTapDown,
    this.onTapUp,
    this.onTapCancel,
    this.onTap,
    this.onDoubleTap,
  });

  /// 单击落地延迟，同时作为双击判定窗口。详见类文档。
  final Duration singleTapDelay;
  bool _secondTap = false;

  static bool _defaultButtonAcceptBehavior(int buttons) =>
      buttons == kPrimaryButton;

  GestureTapDownCallback? onTapDown;

  GestureTapUpCallback? onTapUp;

  GestureTapCancelCallback? onTapCancel;

  GestureTapCallback? onTap;

  /// 双击回调。参数是**第二次按下**的详情，便于按位置分区（左/中/右），
  /// 与框架 [DoubleTapGestureRecognizer.onDoubleTapDown] 的语义保持一致。
  ///
  /// 为 null 时不做双击判定，所有点击都按单击处理。
  GestureTapDownCallback? onDoubleTap;

  PointerUpEvent? _up;
  int? _activePointer;
  bool _sentTapDown = false;
  bool _wonArena = false;
  Offset? _initialPosition;
  TapDownDetails? _downDetails;

  /// 本轮手势是否已经回调过，避免竞技场随后 accept/reject 时重复触发。
  bool _dispatched = false;

  /// 待派发的单击（延后 [singleTapDelay] 落地）。
  Timer? _singleTapTimer;
  PointerUpEvent? _pendingTapEvent;

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _activePointer == null && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _reset(event.pointer);
    final pending = _pendingTapEvent;
    if (pending != null) {
      // 计时器限制实际等待时间，事件时间戳额外排除主线程繁忙时积压的点击。
      final elapsed = event.timeStamp - pending.timeStamp;
      _secondTap =
          onDoubleTap != null &&
          event.kind == pending.kind &&
          !elapsed.isNegative &&
          elapsed <= singleTapDelay &&
          (event.position - pending.position).distance <= kDoubleTapSlop;
      _cancelPendingSingleTap();
      // 相距太远的两次点击独立处理，不能用第二次覆盖第一次。
      if (!_secondTap) _handleTapUp(pending);
    }
    _handleTapDown(event);
    _initialPosition = event.position;
    _downDetails = TapDownDetails(
      globalPosition: event.position,
      localPosition: event.localPosition,
      kind: event.kind,
    );
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _activePointer) {
      resolvePointer(event.pointer, GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
      return;
    }

    if (event is PointerMoveEvent) {
      _handlePointerMove(event);
    } else if (event is PointerUpEvent) {
      _up = event;
      _handlePointerUp(event);
    } else if (event is PointerCancelEvent) {
      resolve(GestureDisposition.rejected);
    }

    stopTrackingIfPointerNoLongerDown(event);
  }

  void _handleTapDown(PointerDownEvent event) {
    if (_sentTapDown) return;
    _sentTapDown = true;

    if (onTapDown != null) {
      final details = TapDownDetails(
        globalPosition: event.position,
        localPosition: event.localPosition,
        kind: event.kind,
      );
      invokeCallback<void>('onTapDown', () => onTapDown!(details));
    }
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if ((event.position - _initialPosition!).distanceSquared > 4.0) {
      resolve(GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (_dispatched) return;
    _dispatched = true;

    if (_secondTap) {
      final callback = onDoubleTap;
      final details = _downDetails;
      if (callback != null && details != null) {
        invokeCallback<void>('onDoubleTap', () => callback(details));
      }
    } else {
      _dispatchSingleTap(event);
    }
    _reset();
  }

  /// 派发单击：存在双击回调时延后 [singleTapDelay]，给第二下留判定时间；
  /// 否则立即派发（无歧义）。
  void _dispatchSingleTap(PointerUpEvent event) {
    if (onDoubleTap == null || singleTapDelay <= Duration.zero) {
      _handleTapUp(event);
      return;
    }
    _pendingTapEvent = event;
    _singleTapTimer?.cancel();
    _singleTapTimer = Timer(singleTapDelay, () {
      _singleTapTimer = null;
      final pending = _pendingTapEvent;
      _pendingTapEvent = null;
      if (pending == null) return;
      _handleTapUp(pending);
    });
  }

  void _cancelPendingSingleTap() {
    _singleTapTimer?.cancel();
    _singleTapTimer = null;
    _pendingTapEvent = null;
  }

  void _handleTapUp(PointerUpEvent event) {
    if (onTapUp != null) {
      final details = TapUpDetails(
        globalPosition: event.position,
        localPosition: event.localPosition,
        kind: event.kind,
      );
      invokeCallback<void>('onTapUp', () => onTapUp!(details));
    }

    if (onTap != null) {
      invokeCallback<void>('onTap', onTap!);
    }
  }

  void _cancelGesture(String reason) {
    if (_sentTapDown && onTapCancel != null) {
      invokeCallback<void>('onTapCancel: $reason', onTapCancel!);
    }
    _reset();
  }

  void _reset([int? pointer]) {
    _secondTap = false;
    _activePointer = pointer;
    _up = null;
    _sentTapDown = false;
    _wonArena = false;
    _dispatched = false;
    _downDetails = null;
  }

  @override
  void acceptGesture(int pointer) {
    super.acceptGesture(pointer);

    if (pointer == _activePointer) {
      _wonArena = true;

      // 常规路径下单击已在 _handlePointerUp 里按 singleTapDelay 延后派发；
      // 这里只兜底"指针抬起前竞技场已提前 sweep"的次序，且同样走延后派发，
      // 避免绕过延迟导致双击闪烁。
      if (_up != null && !_dispatched) {
        _handlePointerUp(_up!);
      }
    }
  }

  @override
  void rejectGesture(int pointer) {
    super.rejectGesture(pointer);

    if (pointer == _activePointer) {
      // 已回调过（抬起即回调）时只做状态清理，不再补报 cancel；
      // 未回调过（如长按先赢下竞技场）则正常走 cancel。
      if (_dispatched) {
        _reset();
      } else {
        _cancelGesture('gesture rejected by arena');
      }
      stopTrackingPointer(pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _initialPosition = null;
  }

  @override
  void dispose() {
    _cancelPendingSingleTap();
    super.dispose();
  }

  @override
  void resolve(GestureDisposition disposition) {
    if (_wonArena && disposition == GestureDisposition.rejected) {
      _cancelGesture('spontaneous');
    }
    super.resolve(disposition);
  }

  @override
  String get debugDescription => 'immediate tap';

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
      ..add(IntProperty('activePointer', _activePointer))
      ..add(
        FlagProperty(
          'sentTapDown',
          value: _sentTapDown,
          ifTrue: 'has sentTapDown',
        ),
      )
      ..add(FlagProperty('wonArena', value: _wonArena, ifTrue: 'wonArena'))
      ..add(
        FlagProperty('dispatched', value: _dispatched, ifTrue: 'dispatched'),
      )
      ..add(
        DiagnosticsProperty<PointerUpEvent>(
          'pointerUpEvent',
          _up,
          defaultValue: null,
        ),
      );
  }
}
