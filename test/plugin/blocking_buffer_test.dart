import 'package:PiliPlus/plugin/pl_player/utils/playback_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isBlockingBufferState', () {
    test('does not block healthy playback when core-idle briefly reports buffering', () {
      expect(
        isBlockingBufferState(
          buffering: true,
          pausedForCache: 'no',
          demuxerCacheDuration: '8.250000',
        ),
        isFalse,
      );
    });

    test('blocks an actual cache underrun', () {
      expect(
        isBlockingBufferState(
          buffering: true,
          pausedForCache: 'yes',
          demuxerCacheDuration: '0.000000',
        ),
        isTrue,
      );
    });

    test('clears the blocking state when playback resumes', () {
      expect(
        isBlockingBufferState(
          buffering: false,
          pausedForCache: 'yes',
          demuxerCacheDuration: '0.000000',
        ),
        isFalse,
      );
    });

    test('uses exhausted cache when paused-for-cache is unavailable', () {
      expect(
        isBlockingBufferState(
          buffering: true,
          pausedForCache: 'unavailable',
          demuxerCacheDuration: '0.000000',
        ),
        isTrue,
      );
      expect(
        isBlockingBufferState(
          buffering: true,
          pausedForCache: 'unavailable',
          demuxerCacheDuration: '0.500000',
        ),
        isFalse,
      );
    });
  });
}
