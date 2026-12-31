import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/plugin/pl_player/utils/cdn_routes.dart';

/// One short range request, independent of API cookies and retry interceptors.
class CdnProbeClient {
  static const bytes = 64 * 1024;
  final _http = HttpClient()..autoUncompress = false;

  Future<double?> measure(Uri uri) async {
    final elapsed = Stopwatch()..start();
    final request = await _http.getUrl(uri);
    request.followRedirects = false;
    request.headers
      ..set(HttpHeaders.userAgentHeader, BrowserUa.pc)
      ..set(HttpHeaders.refererHeader, HttpString.baseUrl)
      ..set(HttpHeaders.acceptEncodingHeader, 'identity')
      ..set(HttpHeaders.rangeHeader, 'bytes=0-${bytes - 1}');
    final response = await request.close();
    final range = response.headers.value(HttpHeaders.contentRangeHeader);
    if (response.statusCode != HttpStatus.partialContent ||
        range == null ||
        !range.startsWith('bytes 0-${bytes - 1}/') ||
        (response.contentLength != -1 && response.contentLength != bytes)) {
      await response.listen(null).cancel();
      return null;
    }
    int? firstByte;
    var count = 0;
    await for (final chunk in response) {
      if (chunk.isEmpty) continue;
      firstByte ??= elapsed.elapsedMicroseconds;
      count += chunk.length;
      if (count >= bytes) break;
    }
    if (count != bytes || firstByte == null) return null;
    // Estimate effective bytes/s for a 256 KiB playback chunk. Charge
    // connection setup once and extrapolate only the payload transfer.
    final transfer = elapsed.elapsedMicroseconds - firstByte;
    return bytes * 4e6 / (firstByte + 4 * transfer).clamp(1, double.infinity);
  }

  void close() => _http.close(force: true);
}

/// At most one race across the shared player. A timeout keeps completed
/// samples, while cancellation discards the entire race.
class CdnProbe {
  CdnProbe({CdnProbeClient Function()? create, DateTime Function()? now})
    : _create = create ?? CdnProbeClient.new,
      _now = now ?? DateTime.now;

  static final shared = CdnProbe();
  final CdnProbeClient Function() _create;
  final DateTime Function() _now;
  DateTime? _last;
  CdnProbeClient? _active;
  Timer? _deadline;

  void cancel() {
    _deadline?.cancel();
    _deadline = null;
    final client = _active;
    _active = null;
    client?.close();
  }

  void start(CdnRoutes routes, bool Function() eligible) {
    if (_active != null) return;
    final now = _now();
    final last = _last;
    if (last != null && now.difference(last) < const Duration(minutes: 5)) {
      return;
    }
    final urls = routes.probeCandidates();
    if (urls.length < 2 || !eligible()) return;
    final CdnProbeClient client;
    try {
      client = _create();
    } catch (_) {
      // Optional probing must not prevent the media source from opening.
      return;
    }
    _active = client;
    _last = now;
    final results = <String, double>{};
    void finish() {
      if (!identical(_active, client)) return;
      cancel();
      if (routes.history.network != 'wifi' || !eligible() || results.isEmpty) {
        return;
      }
      results.forEach(routes.history.recordProbe);
      routes.updateRanking();
    }

    _deadline = Timer(const Duration(milliseconds: 1200), finish);
    unawaited(
      Future.wait(
        urls.map((uri) async {
          try {
            final speed = await client.measure(uri);
            if (speed != null) results[uri.host] = speed;
          } catch (_) {
            // Timeouts, rejected ranges and cancellation are not playback failures.
          }
        }),
      ).then((_) => finish()),
    );
  }
}
