import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:audio_session/audio_session.dart';

/// A queued focus operation only runs while no newer operation has superseded
/// it. This prevents a delayed abandon from cancelling a newer play request.
bool shouldApplyAudioFocusRequest({
  required int requestGeneration,
  required int latestGeneration,
}) => requestGeneration >= latestGeneration;

class AudioSessionHandler {
  late final AudioSession _session;
  late final Future<void> _ready;
  bool _playInterrupted = false;
  bool _isDucked = false;
  double? _volumeBeforeDuck;
  PlPlayerController? _duckedPlayer;
  PlPlayerController? _interruptedPlayer;
  Future<void> _focusQueue = Future<void>.value();
  int _focusRequestGeneration = 0;

  Future<bool> setActive(bool active) {
    final requestGeneration = ++_focusRequestGeneration;
    // Audio focus requests and abandons must be serialized.  A completion,
    // user pause, interruption recovery and a new play request can otherwise
    // cross each other and leave Android holding (or having lost) focus.
    final operation = _focusQueue.then((_) async {
      await _ready;
      if (!active) {
        // A pause followed quickly by play must leave the latest activation
        // intact. The stale abandon may have been queued before that play
        // request but executes after it.
        if (!shouldApplyAudioFocusRequest(
          requestGeneration: requestGeneration,
          latestGeneration: _focusRequestGeneration,
        )) {
          return true;
        }
        _restoreDuckedVolume();
        return _session.setActive(false);
      }

      // Always request focus on play.  The session may still be configured as
      // active after another app took focus, so de-duplicating this call would
      // prevent the app from reclaiming focus when playback is started again.
      if (!shouldApplyAudioFocusRequest(
        requestGeneration: requestGeneration,
        latestGeneration: _focusRequestGeneration,
      )) {
        return true;
      }
      return _session.setActive(true);
    });
    _focusQueue = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return operation;
  }

  AudioSessionHandler() {
    _ready = _initSession();
  }

  Future<void> _initSession() async {
    _session = await AudioSession.instance;
    await _session.configure(const AudioSessionConfiguration.music());

    _session.interruptionEventStream.listen((event) async {
      final player = PlPlayerController.instance;
      final playerStatus = player?.playerStatus;
      if (event.begin) {
        if (player == null || playerStatus != PlayerStatus.playing) return;
        switch (event.type) {
          case AudioInterruptionType.duck:
            if (!_isDucked) {
              final volume = PlPlayerController.getVolumeIfExists();
              if (volume != null) {
                _volumeBeforeDuck = volume;
                _duckedPlayer = player;
                _isDucked = true;
                PlPlayerController.setVolumeIfExists(
                  volume * 0.5,
                  showIndicator: false,
                );
              }
            }
            break;
          case AudioInterruptionType.pause:
            videoPlayerServiceHandler?.pauseForInterruption();
            await PlPlayerController.pauseIfExists(isInterrupt: true);
            _playInterrupted = true;
            _interruptedPlayer = player;
            break;
          case AudioInterruptionType.unknown:
            videoPlayerServiceHandler?.pauseForInterruption();
            await PlPlayerController.pauseIfExists(isInterrupt: true);
            // Unknown interruptions (including permanent focus loss) must not
            // be resumed automatically when the platform later reports gain.
            _playInterrupted = false;
            _interruptedPlayer = null;
            break;
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            // Preserve a manual volume change made while ducked.
            _restoreDuckedVolume();
            break;
          case AudioInterruptionType.pause:
            final shouldResume =
                _playInterrupted &&
                identical(_interruptedPlayer, PlPlayerController.instance) &&
                PlPlayerController.getPlayerStatusIfExists() ==
                    PlayerStatus.paused;
            _playInterrupted = false;
            _interruptedPlayer = null;
            if (shouldResume) {
              videoPlayerServiceHandler?.clearInterruption();
              PlPlayerController.playIfExists();
            } else {
              videoPlayerServiceHandler?.clearInterruption();
            }
            break;
          case AudioInterruptionType.unknown:
            _playInterrupted = false;
            _interruptedPlayer = null;
            videoPlayerServiceHandler?.clearInterruption();
            break;
        }
      }
    });

    // 耳机拔出暂停
    _session.becomingNoisyEventStream.listen((_) {
      PlPlayerController.pauseIfExists();
    });
  }

  /// Prevents a focus interruption from resuming playback after a user pause.
  void cancelInterruptionResume() {
    _playInterrupted = false;
    _interruptedPlayer = null;
  }

  void _restoreDuckedVolume() {
    if (!_isDucked) return;
    final volumeBeforeDuck = _volumeBeforeDuck;
    final samePlayer = identical(_duckedPlayer, PlPlayerController.instance);
    final currentVolume = samePlayer
        ? PlPlayerController.getVolumeIfExists()
        : null;
    if (currentVolume != null && volumeBeforeDuck != null) {
      final duckedVolume = volumeBeforeDuck * 0.5;
      if ((currentVolume - duckedVolume).abs() < 0.01) {
        PlPlayerController.setVolumeIfExists(
          volumeBeforeDuck,
          showIndicator: false,
        );
      }
    }
    _isDucked = false;
    _volumeBeforeDuck = null;
    _duckedPlayer = null;
  }
}
