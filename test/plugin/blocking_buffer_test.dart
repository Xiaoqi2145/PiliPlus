import 'package:PiliPlus/plugin/pl_player/utils/playback_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlaybackStateGeneration', () {
    test(
      'a newer state invalidates every callback from the previous state',
      () {
        final generation = PlaybackStateGeneration();
        final completed = generation.next();
        final nextPlay = generation.next();

        expect(generation.isCurrent(completed), isFalse);
        expect(generation.canApply(completed), isFalse);
        expect(generation.isCurrent(nextPlay), isTrue);
        expect(generation.canApply(nextPlay), isTrue);
      },
    );

    test('stale completion cannot publish after a new play request', () {
      final generation = PlaybackStateGeneration();
      final completion = generation.next();
      final play = generation.next();

      var publishedPlaying = false;
      if (generation.canApply(play)) publishedPlaying = true;
      if (generation.canApply(completion)) publishedPlaying = false;

      expect(publishedPlaying, isTrue);
      expect(generation.current, play);
    });
  });

  group('shouldReopenStalledMedia', () {
    test('does not reopen healthy playback after a transient error event', () {
      expect(
        shouldReopenStalledMedia(
          wantsPlayback: true,
          playing: true,
          completed: false,
          buffering: false,
          stalledFor: const Duration(seconds: 3),
        ),
        isFalse,
      );
    });

    test('does not reopen while playback is still buffering', () {
      expect(
        shouldReopenStalledMedia(
          wantsPlayback: true,
          playing: false,
          completed: false,
          buffering: true,
          stalledFor: const Duration(seconds: 3),
        ),
        isFalse,
      );
    });

    test('reopens only after playback has actually stayed stalled', () {
      expect(
        shouldReopenStalledMedia(
          wantsPlayback: true,
          playing: false,
          completed: false,
          buffering: false,
          stalledFor: const Duration(milliseconds: 1499),
        ),
        isFalse,
      );
      expect(
        shouldReopenStalledMedia(
          wantsPlayback: true,
          playing: false,
          completed: false,
          buffering: false,
          stalledFor: const Duration(milliseconds: 1500),
        ),
        isTrue,
      );
    });
  });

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

  group('BlockingBufferDetector', () {
    testWidgets('short core-idle gap never shows the buffering indicator', (
      tester,
    ) async {
      final states = <bool>[];
      final detector = BlockingBufferDetector(
        readProperty: (name) => switch (name) {
          'paused-for-cache' => 'no',
          'demuxer-cache-duration' => '8.000000',
          _ => '',
        },
        onChanged: states.add,
      );
      void setBuffering(bool value) => detector.update(value);
      addTearDown(detector.dispose);

      setBuffering(true);
      await tester.pump(const Duration(milliseconds: 100));
      expect(states, isEmpty);

      setBuffering(false);
      await tester.pump(const Duration(seconds: 1));
      expect(states, isEmpty);
    });

    testWidgets('seek cache pause is detected after a distinct true event', (
      tester,
    ) async {
      final states = <bool>[];
      var pausedForCache = 'no';
      final detector = BlockingBufferDetector(
        readProperty: (name) => switch (name) {
          'paused-for-cache' => pausedForCache,
          'demuxer-cache-duration' => '0.000000',
          _ => '',
        },
        onChanged: states.add,
      );
      void setBuffering(bool value) => detector.update(value);
      addTearDown(detector.dispose);

      setBuffering(true);
      expect(states, isEmpty);
      pausedForCache = 'yes';
      await tester.pump(const Duration(milliseconds: 100));
      expect(states, [true]);

      // media_kit does not emit another true when paused-for-cache changes.
      await tester.pump(const Duration(seconds: 1));
      expect(states, [true]);

      pausedForCache = 'no';
      setBuffering(false);
      expect(states, [true, false]);
      await tester.pump(const Duration(seconds: 1));
      expect(states, [true, false]);
    });

    testWidgets('sustained core-idle stall shows the buffering indicator', (
      tester,
    ) async {
      final states = <bool>[];
      final detector = BlockingBufferDetector(
        readProperty: (name) => switch (name) {
          'paused-for-cache' => 'no',
          'demuxer-cache-duration' => '8.000000',
          _ => '',
        },
        onChanged: states.add,
      );
      void setBuffering(bool value) => detector.update(value);
      addTearDown(detector.dispose);

      setBuffering(true);
      await tester.pump(const Duration(milliseconds: 249));
      expect(states, isEmpty);
      await tester.pump(const Duration(milliseconds: 2));
      expect(states, [true]);

      setBuffering(false);
      expect(states, [true, false]);
    });
  });
}
