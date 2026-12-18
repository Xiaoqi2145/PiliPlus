import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class WindowsMedia {
  static const _channel = MethodChannel('piliplus/windows_media');

  // The handler and channel live for the lifetime of the main engine.
  static void attach(AudioHandler handler) {
    MediaItem? published;
    var available = true;

    Future<void> update() async {
      if (!available) return;
      final item = handler.mediaItem.value;
      final state = handler.playbackState.value;
      try {
        if (item == null || state.processingState == .idle) {
          if (published == null) return;
          published = null;
          await _channel.invokeMethod<void>('clear');
          return;
        }
        final changed = !identical(item, published);
        published = item;
        final live = item.isLive == true;
        final duration = live ? 0 : item.duration?.inMilliseconds ?? 0;
        await _channel.invokeMethod<void>('update', {
          if (changed) ...{
            'title': item.title,
            'artist': item.artist ?? '',
          },
          'live': live,
          'duration': duration,
          'position': state.position.inMilliseconds.clamp(0, duration),
          'speed': state.speed,
          'playing': state.playing,
        });
      } on PlatformException catch (error) {
        available = false;
        debugPrint('Windows media controls unavailable: $error');
      }
    }

    _channel.setMethodCallHandler((call) async {
      final item = published;
      if (item == null || !available) return;
      if (call.method == 'play') return handler.play();
      if (call.method == 'pause') return handler.pause();
      if (item.isLive == true) return;
      switch (call.method) {
        case 'next':
          await handler.skipToNext();
        case 'previous':
          await handler.skipToPrevious();
        case 'forward':
          await handler.fastForward();
        case 'rewind':
          await handler.rewind();
        case 'seek':
          await handler.seek(Duration(milliseconds: call.arguments as int));
      }
    });
    handler.mediaItem.listen((_) => unawaited(update()));
    handler.playbackState.listen((_) => unawaited(update()));
  }
}
