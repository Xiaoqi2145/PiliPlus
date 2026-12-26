import 'dart:io';

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/media_list/media_list.dart';
import 'package:PiliPlus/models_new/media_list/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/section.dart';
import 'package:PiliPlus/models_new/video/video_detail/ugc_season.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _Player extends Fake implements PlPlayerController {
  @override
  PlayRepeat playRepeat = PlayRepeat.listCycle;
  int replays = 0;

  @override
  Future<void> play({bool repeat = false, bool hideControls = true}) async {
    if (repeat) replays++;
  }
}

class _Video extends Fake implements VideoDetailController {
  @override
  final _Player plPlayerController = _Player();
  @override
  final cid = 11.obs;
  @override
  String bvid = 'BV1';
  @override
  bool isPlayAll = false;
  @override
  bool get isClosed => false;
  @override
  final mediaList = <MediaListItemModel>[].obs;
  @override
  Future<MediaListItemModel?> nextInMediaCycle() async => mediaList.first;
}

class _Ugc extends UgcIntroController {
  final _video = _Video();
  @override
  _Video get videoDetailCtr => _video;
  BaseEpisodeItem? changed;

  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
  }) async {
    changed = episode;
    return true;
  }
}

class _Local extends LocalIntroController {
  final _video = _Video();
  @override
  _Video get videoDetailCtr => _video;
}

class _File extends Fake implements BiliDownloadEntryInfo {}

void main() {
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('piliplus-loop-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('standalone video replays only in list cycle', () {
    final c = _Ugc();
    final player = c.videoDetailCtr.plPlayerController;
    expect(c.nextPlay(), isTrue);
    player.playRepeat = PlayRepeat.listOrder;
    expect(c.nextPlay(), isFalse);
    expect(player.replays, 1);
    expect(c.changed, isNull);
  });

  test('single item season replays instead of stopping', () {
    final c = _Ugc();
    c.videoDetail.value.ugcSeason = UgcSeason(
      sections: [
        SectionItem(episodes: [EpisodeItem(cid: 11, bvid: 'BV1')]),
      ],
    );
    expect(c.nextPlay(), isTrue);
    expect(c.videoDetailCtr.plPlayerController.replays, 1);
    expect(c.changed, isNull);
  });

  for (final lastCid in [11, 12]) {
    test('playlist wraps to the first part from CID $lastCid', () async {
      final c = _Ugc();
      final video = c.videoDetailCtr
        ..isPlayAll = true
        ..cid.value = lastCid;
      video.mediaList.add(
        MediaListItemModel(bvid: video.bvid, pages: [Page(id: 11)]),
      );
      if (lastCid == 12) {
        c.videoDetail.value.pages = [Part(cid: 11), Part(cid: 12)];
      }
      expect(c.nextPlay(), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(video.plPlayerController.replays, lastCid == 11 ? 1 : 0);
      expect(c.changed?.cid, lastCid == 11 ? null : 11);
    });
  }

  test('single local file uses the same player replay path', () {
    final c = _Local()
      ..list = <BiliDownloadEntryInfo>[_File()].obs
      ..index.value = 0;
    expect(c.nextPlay(), isTrue);
    expect(c.videoDetailCtr.plPlayerController.replays, 1);
  });
}
