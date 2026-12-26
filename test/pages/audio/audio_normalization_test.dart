import 'package:PiliPlus/models/video/play/url.dart' show Volume;
import 'package:PiliPlus/pages/audio/offline_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';

class _Player extends Fake implements Player {
  double? volume;
  String? af;
  @override
  Future<void> setVolume(double volume, {bool synchronized = true}) async {
    this.volume = volume;
  }

  @override
  void setProperty(String property, String value) {
    expect(property, 'af');
    af = value;
  }
}

class _Listener extends OfflineAudioController {
  final _volume = RxDouble(1);

  @override
  RxDouble get desktopVolume => _volume;
  @override
  Map<String, String>? audioFilterExtras(
    Volume? volume, {
    Map<String, String>? map,
  }) => volume == null ? null : {'lavfi-complex': 'filter-${volume.measuredI}'};
}

void main() {
  test(
    'source carries measurements across recovery but not into the next track',
    () {
      final listener = _Listener();
      final volume = Volume(
        measuredI: -18,
        measuredLra: 1,
        measuredTp: -3,
        measuredThreshold: -25,
        targetOffset: 0,
        targetI: -16,
        targetTp: -1,
      );
      final media = listener.buildAudioMedia('audio', volume: volume);
      final retry = media.copyWith(start: const Duration(seconds: 30));
      expect(retry.extras?['lavfi-complex'], 'filter--18');
      expect(listener.buildAudioMedia('next', volume: null).extras, isNull);
    },
  );
  test('boost is limited and mute clears and restores gain', () {
    final player = _Player();
    final listener = _Listener()
      ..player = player
      ..setVolume(1.5);
    expect(player.volume, 100);
    final boost = player.af;
    expect(boost, startsWith('alimiter='));
    listener.toggleVolume();
    expect(player.af, '');
    expect(player.volume, 0);
    listener.toggleVolume();
    expect(player.af, boost);
    expect(player.volume, 100);
    listener.setVolume(.5);
    expect(player.af, '');
    expect(player.volume, 50);
  });
}
