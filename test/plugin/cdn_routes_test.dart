import 'package:PiliPlus/plugin/pl_player/utils/cdn_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const v = 'https://one.example/upgcxcode/v';
  const v2 = 'https://two.example/upgcxcode/v?sig=A%2Fb%3D';
  const a = 'https://one.example/upgcxcode/a';
  const a2 = 'https://two.example/upgcxcode/a';
  late DateTime now;
  late CdnHistory history;
  setUp(() {
    now = DateTime.utc(2026);
    history = CdnHistory(now: () => now)..network = 'wifi';
  });
  CdnRoutes routes({bool adaptive = true}) => CdnRoutes(
    CdnTrack(v, [v, 'file:///bad', v2, v2], adaptive: adaptive),
    CdnTrack(a, [a2], adaptive: adaptive),
    history,
  );

  test('signed alternatives are used once per representation', () {
    final r = routes();
    expect(r.advance('Failed to open $v', audioOnly: false), isTrue);
    expect(r.video, v2);
    expect(r.audio, a);
    expect(r.mediaUri(false), contains('%${v2.length}%$v2;'));
    expect(r.advance('Failed to open $v2', audioOnly: false), isFalse);
    expect(r.audio, a);
    expect(routes().video, v); // Both nodes have failed.
    expect(routes(adaptive: false).video, v);
    now = now.add(const Duration(minutes: 4));
    expect(routes().video, v);
  });

  test('standalone errors never rotate or penalize video', () {
    final r = routes();
    expect(r.advance('tcp: ffurl_read returned -1', audioOnly: true), isTrue);
    expect(r.mediaUri(true), a2);
    expect(r.mediaUri(false), contains(v));
    expect(routes().audio, a2);
    expect(routes().video, v);
    expect(r.advance('timeout', audioOnly: true), isFalse);
  });

  test('passive samples are throttled, scoped by network and expire', () {
    final r = routes()..advance('error', audioOnly: false, penalize: false);
    var reads = 0;
    double read() {
      reads++;
      return 500000;
    }

    for (final second in [0, 1, 5, 5, 6]) {
      r.observe(second, read, audioOnly: false);
    }
    expect(reads, 1);
    expect(routes().video, v);
    r.observe(10, read, audioOnly: false);
    expect(routes().video, v2);
    expect(routes(adaptive: false).video, v);
    history.network = 'mobile';
    expect(routes().video, v);
    history.network = 'wifi';
    expect(routes().video, v2);
    now = now.add(const Duration(minutes: 31));
    expect(routes().video, v);
  });

  test('mixed hosts do not receive the aggregate DASH speed', () {
    final r = routes()
      ..advance('Failed to open $a', audioOnly: false, penalize: false)
      ..observe(5, () => fail('mixed hosts'), audioOnly: false)
      ..observe(10, () => 0, audioOnly: true)
      ..observe(15, () => double.nan, audioOnly: true);
    expect(history.score('two.example', true), 0);
    r
      ..observe(20, () => 2000, audioOnly: true)
      ..observe(25, () => 3000, audioOnly: true);
    expect(history.score('two.example', true), 2250);
    expect(routes().audio, a2);
    expect(routes().video, v);
  });

  test('only transport errors enter the failover path', () {
    expect(CdnRoutes.networkError('Could not open codec'), isFalse);
    expect(CdnRoutes.networkError('Failed to open file'), isFalse);
    expect(CdnRoutes.networkError('Failed to open $v'), isTrue);
    expect(CdnRoutes.networkError('https: HTTP error 403 Forbidden'), isTrue);
  });

  testWidgets('progress, cancellation and error bursts guard retries', (
    tester,
  ) async {
    final retry = CdnRetry();
    var position = Duration.zero;
    var count = 0;
    void schedule() => retry.schedule(() => position, (stalled) async {
      if (stalled()) count++;
    });
    schedule();
    position = const Duration(seconds: 1);
    await tester.pump(const Duration(seconds: 2));
    expect(count, 0);
    schedule();
    retry.cancel();
    await tester.pump(const Duration(seconds: 2));
    expect(count, 0);
    schedule();
    await tester.pump(const Duration(seconds: 1));
    schedule();
    await tester.pump(const Duration(seconds: 1));
    expect(count, 1);
  });

  test('expired source refresh is bounded per episode', () {
    final retry = CdnRetry();
    expect(retry.allowRefresh(1, now), isTrue);
    expect(retry.allowRefresh(1, now), isFalse);
    now = now.add(const Duration(seconds: 31));
    expect(retry.allowRefresh(1, now), isTrue);
    expect(retry.allowRefresh(2, now), isTrue);
  });
}
