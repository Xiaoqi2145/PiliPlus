// Regression: updatePlayInfo must not report success before the subtitle file exists.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory temporary;

  setUpAll(() async {
    temporary = await Directory.systemTemp.createTemp('piliplus-offline-sub-');
    appSupportDirPath = temporary.path;
    Hive.init(temporary.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    Request();
    Request.dio.interceptors.clear();
    await GStorage.localCache.put(LocalCacheKey.mixinKey, 'audit-key');
    await GStorage.localCache.put(
      LocalCacheKey.timeStamp,
      DateTime.now().millisecondsSinceEpoch,
    );
  });

  tearDownAll(() async {
    await Hive.close();
    await temporary.delete(recursive: true);
  });

  test('update waits for the subtitle download before completing', () async {
    final requested = Completer<void>();
    final release = Completer<void>();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.path.contains('audit-subtitle')) {
            requested.complete();
            await release.future;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: utf8.encode('{"body":[]}'),
              ),
            );
          } else {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': 0,
                  'data': {
                    'subtitle': {
                      'subtitles': [
                        {
                          'id': 100,
                          'lan': 'zh',
                          'lan_doc': 'Chinese',
                          'subtitle_url':
                              'https://example.invalid/audit-subtitle',
                          'type': 0,
                        },
                      ],
                    },
                  },
                },
              ),
            );
          }
        },
      ),
    );
    final entry = BiliDownloadEntryInfo(
      isCompleted: true,
      totalBytes: 1,
      downloadedBytes: 1,
      title: 'audit',
      cover: '',
      preferedVideoQuality: 80,
      guessedTotalBytes: 1,
      totalTimeMilli: 1000,
      danmakuCount: 0,
      avid: 1,
      bvid: 'BV17x411w7KC',
      pageData: PageInfo(cid: 1, page: 1, hasAlias: false, tid: 1),
    )..entryDirPath = temporary.path;
    var completed = false;
    final update = DownloadService().updatePlayInfo(entry).then((result) {
      completed = true;
      return result;
    });
    await requested.future.timeout(const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(completed, isFalse,
        reason: 'update must not finish while the subtitle is still blocked');
    release.complete();
    await update;
    final file = File(entry.subtitles!.first.toPath(temporary.path));
    expect(file.existsSync(), isTrue,
        reason: 'subtitle file must exist once update returns');
  });
}
