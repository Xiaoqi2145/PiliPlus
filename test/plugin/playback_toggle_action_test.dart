import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('paused video resumes through the focus-aware play action', () {
    expect(
      playbackToggleActionFor(
        isLive: false,
        isCompleted: false,
        isPlaying: false,
      ),
      PlaybackToggleAction.play,
    );
  });

  test('playing video pauses through the focus-aware pause action', () {
    expect(
      playbackToggleActionFor(
        isLive: false,
        isCompleted: false,
        isPlaying: true,
      ),
      PlaybackToggleAction.pause,
    );
  });

  test('completed video replays from the beginning', () {
    expect(
      playbackToggleActionFor(
        isLive: false,
        isCompleted: true,
        isPlaying: false,
      ),
      PlaybackToggleAction.play,
    );
  });

  test('live playback still toggles with the native playing state', () {
    expect(
      playbackToggleActionFor(
        isLive: true,
        isCompleted: true,
        isPlaying: true,
      ),
      PlaybackToggleAction.pause,
    );
  });
}
