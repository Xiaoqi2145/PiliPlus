import 'dart:io';

import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/services/audio_session.dart';
import 'package:PiliPlus/services/windows_media.dart';

VideoPlayerServiceHandler? videoPlayerServiceHandler;
AudioSessionHandler? audioSessionHandler;

Future<void> setupServiceLocator() async {
  if (Platform.isWindows) {
    // Windows uses the runner's SMTC bridge instead of audio_service's plugin.
    final handler = VideoPlayerServiceHandler();
    videoPlayerServiceHandler = handler;
    WindowsMedia.attach(handler);
    return;
  }
  final audio = await initAudioService();
  videoPlayerServiceHandler = audio;
  audioSessionHandler = AudioSessionHandler();
}
