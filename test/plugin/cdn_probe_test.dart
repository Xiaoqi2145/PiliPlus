import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/plugin/pl_player/utils/cdn_probe.dart';
import 'package:PiliPlus/plugin/pl_player/utils/cdn_routes.dart';
import 'package:flutter_test/flutter_test.dart';

const a = 'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/v?sign=a%2Fb';
const b = 'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/v';
const c = 'https://upos-sz-mirrorhw.bilivideo.com/upgcxcode/v';
const sound = 'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/audio';

class _LoopbackHttp extends HttpOverrides {}

class _Client implements CdnProbeClient {
  final pending = <String, Completer<double?>>{};
  bool closed = false;
  @override
  Future<double?> measure(Uri uri) =>
      (pending[uri.toString()] = Completer<double?>()).future;

  @override
  void close() => closed = true;
}

void main() {
  late CdnHistory history;
  late CdnProbe probe;
  late _Client client;
  late DateTime now;
  setUp(() {
    now = DateTime.utc(2026);
    history = CdnHistory(now: () => now)..network = 'wifi';
    client = _Client();
    probe = CdnProbe(create: () => client, now: () => now);
  });

  CdnRoutes routes({
    bool adaptive = true,
    bool smart = true,
    List<String> alternatives = const [b, c],
  }) => CdnRoutes(
    CdnTrack(a, alternatives, adaptive: adaptive),
    CdnTrack(sound, const [], adaptive: true),
    history,
    smart: smart,
  );

  test(
    'excludes manual mode, disabled setting, mobile and non-mirror URLs',
    () {
      expect(routes(adaptive: false).probeCandidates(), isEmpty);
      expect(routes(smart: false).probeCandidates(), isEmpty);
      expect(
        routes(
          alternatives: [
            a,
            '$a&other=1',
            '$b?os=mcdn',
            'https://example.org/upgcxcode/v',
            'https://upos-sz-302.bilivideo.com/upgcxcode/v',
            'https://upos-sz-any.bilivideo.com.invalid/upgcxcode/v',
            c,
          ],
        ).probeCandidates().map((u) => u.toString()),
        [a, c],
      );
      history.network = 'mobile';
      expect(routes().probeCandidates(), isEmpty);
    },
  );

  test('an unavailable probe client leaves playback intact', () {
    final unavailable = CdnProbe(
      create: () => throw const SocketException('unavailable'),
    );
    final r = routes();
    unavailable.start(r, () => true);
    expect(r.video, a);
    expect(r.audio, sound);
  });

  testWidgets(
    'late results rank backups without reordering the current source',
    (tester) async {
      final r = routes(alternatives: [c, b]);
      probe.start(r, () => true);
      r.markOpened();
      client.pending[a]!.complete(1000);
      client.pending[c]!.complete(9000);
      await tester.pump();
      expect(r.video, a);
      expect(r.advance('Failed to open $a', audioOnly: false), isTrue);
      expect(r.video, c);
      expect(r.audio, sound);
    },
  );

  testWidgets('cold race uses two signed URLs and fast result before open', (
    tester,
  ) async {
    final r = routes();
    probe.start(r, () => true);
    expect(client.pending.keys, [a, b]);
    client.pending[b]!.complete(9000);
    client.pending[a]!.complete(4000);
    await tester.pump();
    expect(client.closed, isTrue);
    expect(r.video, b);
    expect(r.audio, sound);
    expect(routes().video, b);
    expect(routes().probeCandidates(), isEmpty);
    expect(routes(smart: false).video, a);
    expect(routes(adaptive: false).video, a);
    history.network = 'mobile';
    expect(routes().video, a);
  });

  testWidgets(
    'late probe never replaces open media and timeout closes sockets',
    (tester) async {
      final r = routes();
      probe.start(r, () => true);
      r.markOpened();
      final media = r.mediaUri(false);
      client.pending[b]!.complete(9000);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(client.closed, isTrue);
      expect(r.mediaUri(false), media);
      expect(routes().video, b);
      client.pending[a]!.complete(15000);
      await tester.pump();
      expect(routes().video, b);
    },
  );

  testWidgets(
    'PiP, background, stale source and network changes discard results',
    (tester) async {
      probe.start(routes(), () => false);
      expect(client.pending, isEmpty);
      var eligible = true;
      probe.start(routes(), () => eligible);
      eligible = false;
      client.pending[b]!.complete(9000);
      client.pending[a]!.complete(4000);
      await tester.pump();
      expect(routes().video, a);
      now = now.add(const Duration(minutes: 6));
      client = _Client();
      probe
        ..start(routes(), () => true)
        ..cancel();
      expect(client.closed, isTrue);
      client.pending[b]!.complete(9000);
      client.pending[a]!.complete(4000);
      await tester.pump();
      expect(routes().video, a);
      now = now.add(const Duration(minutes: 6));
      client = _Client();
      probe.start(routes(), () => true);
      history.network = 'mobile';
      client.pending[b]!.complete(9000);
      client.pending[a]!.complete(4000);
      await tester.pump();
      expect(routes().video, a);
      history.network = 'wifi';
      expect(routes().video, a);
    },
  );

  testWidgets(
    'failure does not penalize hosts or probe again during cooldown',
    (tester) async {
      probe.start(routes(), () => true);
      client.pending[b]!.completeError(const SocketException('offline'));
      client.pending[a]!.complete(null);
      await tester.pump();
      expect(routes().video, a);
      expect(routes().probeCandidates(), hasLength(2));
      client = _Client();
      probe.start(routes(), () => true);
      expect(client.pending, isEmpty);
      now = now.add(const Duration(minutes: 5));
      probe.start(routes(), () => true);
      expect(client.pending, hasLength(2));
      probe.cancel();
    },
  );

  test('passive history and failure cooldown override active scores', () {
    final host = Uri.parse(b).host;
    history
      ..recordProbe(host, 9000)
      ..sample(host, false, 1000)
      ..sample(host, false, 1000);
    expect(history.score(host, false), 1000);
    expect(routes().probeCandidates(), isEmpty);
    history.failed(host, false);
    expect(routes().probeCandidates().map((u) => u.toString()), [a, c]);
    now = now.add(const Duration(minutes: 31));
    expect(routes().probeCandidates(), hasLength(2));
  });

  test(
    'HTTP client requests exactly 64 KiB and refuses full bodies and redirects',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final http = HttpOverrides.runWithHttpOverrides(
        CdnProbeClient.new,
        _LoopbackHttp(),
      );
      final requests = <String>[];
      server.listen((request) async {
        requests.add(request.uri.path);
        expect(request.headers.value('range'), 'bytes=0-65535');
        expect(request.headers.value('cookie'), isNull);
        final response = request.response;
        if (request.uri.path == '/range') {
          response.statusCode = 206;
          response.headers.set('content-range', 'bytes 0-65535/100000');
          response.add(Uint8List(65536));
        } else if (request.uri.path == '/redirect') {
          response.statusCode = 302;
          response.headers.set('location', '/range');
        } else {
          response.add(Uint8List(65536));
        }
        await response.close();
      });
      try {
        final base = Uri.parse('http://127.0.0.1:${server.port}');
        expect(await http.measure(base.resolve('/range')), greaterThan(0));
        expect(await http.measure(base.resolve('/full')), isNull);
        expect(await http.measure(base.resolve('/redirect')), isNull);
        expect(requests, ['/range', '/full', '/redirect']);
      } finally {
        http.close();
        await server.close(force: true);
      }
    },
  );
}
