import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/pgc_episode_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/section.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/widgets/section.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Player extends Fake implements PlPlayerController {
  int replays = 0;

  @override
  Future<void> play({bool repeat = false, bool hideControls = true}) async {
    if (repeat) replays++;
  }

  @override
  PlayRepeat get playRepeat => PlayRepeat.listCycle;

  @override
  Future<void> pause({bool notify = true, bool isInterrupt = false}) async {}
}

class _Video extends Fake implements VideoDetailController {
  @override
  final RxInt cid = 11.obs;
  @override
  String bvid = 'BV17x411w7KC';
  @override
  int aid = 170001;
  @override
  int? epId = 100;
  @override
  final RxString cover = ''.obs;
  @override
  SourceType sourceType = SourceType.normal;
  @override
  final _Player plPlayerController = _Player();

  int urlRequests = 0;
  bool urlSucceeds = true;

  @override
  bool get showReply => false;
  @override
  bool get isPlaybackOwnedByPip => false;
  @override
  void makeHeartBeat() {}
  @override
  void onReset({bool isStein = false}) {}
  @override
  Future<bool> queryVideoUrl({
    bool fromReset = false,
    bool autoFullScreenFlag = false,
  }) async {
    urlRequests++;
    return urlSucceeds;
  }
}

class _Pgc extends PgcIntroController {
  _Pgc(this._video);

  final VideoDetailController _video;

  @override
  VideoDetailController get videoDetailCtr => _video;
  @override
  void queryVideoIntro([EpisodeItem? episode]) {}
  @override
  void startTimer() {}
  @override
  Future<void> queryOnlineTotal() async {}
}

_Pgc _sectionController(_Video video) => _Pgc(video)
  ..seasonId = 1
  ..epId = 100
  ..isPgc = false
  ..hasLater = false.obs
  ..episodeType = PgcEpisodeType.section
  ..episodeIndex = -1
  ..sectionIndex = 0
  ..pgcItem = PgcInfoModel(
    sections: [
      Section(
        title: 'A',
        episodes: [
          EpisodeItem(epId: 100, cid: 11, title: 'A first'),
          EpisodeItem(epId: 101, cid: 12, title: 'A second'),
        ],
      ),
      Section(
        title: 'B',
        episodes: [
          EpisodeItem(epId: 200, cid: 21, title: 'B first'),
          EpisodeItem(epId: 201, cid: 22, title: 'B second'),
        ],
      ),
    ],
  );

Future<void> _showSections(WidgetTester tester, _Pgc controller) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SectionPanel(
            pgcController: controller,
            showEpisodes: ({required type, episodeType}) {},
            onChangeEpisode: controller.onChangeEpisode,
          ),
        ),
      ),
    );

void main() {
  late Directory temporaryHive;

  setUpAll(() async {
    temporaryHive = await Directory.systemTemp.createTemp('piliplus-pgc-test-');
    Hive.init(temporaryHive.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.userInfo = await Hive.openBox('userInfo');
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {'code': 0, 'data': <String, dynamic>{}},
            ),
          ),
        ),
      );
  });

  tearDownAll(() async {
    await Hive.close();
    await temporaryHive.delete(recursive: true);
  });

  test('single episode loops without querying the media URL', () {
    final video = _Video();
    final controller = _sectionController(video);
    controller.episodes.removeLast();
    expect(controller.nextPlay(), isTrue);
    expect(video.plPlayerController.replays, 1);
    expect(video.urlRequests, 0);
  });

  test('course initialization accepts an absent related-seasons list', () {
    Get.routing.args = <String, dynamic>{
      'heroTag': 'test-course',
      'seasonId': 1,
      'epId': 100,
      'videoType': VideoType.pugv,
      'pgcItem': PgcInfoModel(
        seasonId: 1,
        episodes: [EpisodeItem(id: 100, cid: 11)],
      ),
    };
    expect(_Pgc(_Video()).onInit, returnsNormally);
  });

  testWidgets('browsing extra sections preserves sharing and next episode', (
    tester,
  ) async {
    final controller = _sectionController(_Video());
    await _showSections(tester, controller);
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();

    expect(find.text('B first'), findsOneWidget);
    expect(controller.sectionIndex, 0);
    expect(controller.findEpisode(controller.cid.value).epId, 100);

    expect(controller.nextPlay(), isTrue);
    await tester.pumpAndSettle();
    expect(controller.cid.value, 12);
    expect(find.text('A second'), findsOneWidget);
  });

  testWidgets('selecting an extra switches the playing section and next list', (
    tester,
  ) async {
    final controller = _sectionController(_Video());
    await _showSections(tester, controller);
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B first'));
    await tester.pumpAndSettle();

    expect(controller.cid.value, 21);
    expect(controller.sectionIndex, 1);
    expect(controller.pvIndex, 0);
    expect(controller.findEpisode(21).epId, 200);
    expect(controller.nextPlay(), isTrue);
    await tester.pumpAndSettle();
    expect(controller.cid.value, 22);
    expect(controller.pvIndex, 1);
  });

  testWidgets('failed extra selection restores the previous playing section', (
    tester,
  ) async {
    final video = _Video()..urlSucceeds = false;
    final controller = _sectionController(video);
    await _showSections(tester, controller);
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B second'));
    await tester.pumpAndSettle();

    expect(controller.cid.value, 11);
    expect(controller.epId, 100);
    expect(controller.sectionIndex, 0);
    expect(controller.pvIndex, 0);
    expect(controller.episodeIndex, -1);
    expect(controller.episodeType, PgcEpisodeType.section);
    expect(controller.findEpisode(11).epId, 100);
  });

  test(
    'failed switch to the main episodes restores the extra episode type',
    () async {
      final controller = _sectionController(_Video()..urlSucceeds = false);
      final mainEpisode = EpisodeItem(epId: 300, cid: 31);
      controller.pgcItem.episodes = [mainEpisode];

      expect(
        await controller.onChangeEpisode(
          mainEpisode,
          episodeType: PgcEpisodeType.episode,
        ),
        isFalse,
      );
      expect(controller.episodeType, PgcEpisodeType.section);
      expect(controller.episodeIndex, -1);
      expect(controller.pvIndex, 0);
      expect(controller.findEpisode(controller.cid.value).epId, 100);
    },
  );

  for (final type in [1, 4]) {
    testWidgets('opening animation type $type preserves its playback type', (
      tester,
    ) async {
      addTearDown(Get.reset);
      Request();
      final interceptors = Request.dio.interceptors.toList();
      addTearDown(() {
        Request.dio.interceptors
          ..clear()
          ..addAll(interceptors);
      });
      Request.dio.interceptors
        ..clear()
        ..add(
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': 0,
                  'result': {
                    'season_id': 99,
                    'type': type,
                    'episodes': [
                      {'ep_id': 100, 'cid': 11, 'bvid': 'BV17x411w7KC'},
                    ],
                  },
                },
              ),
            ),
          ),
        );
      Map? captured;
      await tester.pumpWidget(
        GetMaterialApp(
          builder: FlutterSmartDialog.init(),
          initialRoute: '/',
          getPages: [
            GetPage(name: '/', page: () => const SizedBox()),
            GetPage(
              name: '/videoV',
              page: () {
                captured = Map.of(Get.arguments as Map);
                return const SizedBox();
              },
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() => PageUtils.viewPgc(seasonId: 99));
      await tester.pumpAndSettle();
      expect(captured, isNotNull);
      expect(captured!['pgcType'], type);
      await tester.pumpWidget(const SizedBox());
      Get.reset();
    });
  }
}
