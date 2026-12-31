import 'dart:async';

/// Coalesce mpv error bursts. Never reopen a stream that is advancing.
class CdnRetry {
  Timer? _timer;
  int _generation = 0;
  bool get pending => _timer?.isActive == true;
  int? _refreshedCid;
  DateTime? _lastRefresh;

  bool allowRefresh(int? cid, DateTime now) {
    final last = _lastRefresh;
    if (last != null &&
        cid == _refreshedCid &&
        now.difference(last) < const Duration(seconds: 30)) {
      return false;
    }
    _lastRefresh = now;
    _refreshedCid = cid;
    return true;
  }

  void cancel() {
    _generation++;
    _timer?.cancel();
  }

  void schedule(
    Duration Function() position,
    Future<void> Function(bool Function() stalled) recover,
  ) {
    if (pending) return;
    final generation = ++_generation;
    final start = position();
    bool stalled() => generation == _generation && position() == start;
    _timer = Timer(const Duration(seconds: 2), () {
      if (stalled()) unawaited(recover(stalled));
    });
  }
}

/// Session-only. Never store signed URLs in the shared cache.
class CdnHistory {
  CdnHistory({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final shared = CdnHistory();
  final DateTime Function() _now;
  String network = 'unknown';
  final _entries = <(String, String, bool), _Quality>{};

  _Quality _quality(String host, bool audio) {
    final key = (network, host, audio);
    final now = _now();
    final existing = _entries[key];
    if (existing != null &&
        now.difference(existing.updated) < const Duration(minutes: 30)) {
      return existing;
    }
    if (_entries.length >= 128) _entries.remove(_entries.keys.first);
    return _entries[key] = _Quality(now);
  }

  void sample(String host, bool audio, double speed) {
    if (!speed.isFinite || speed <= 0) return;
    final q = _quality(host, audio);
    q
      ..updated = _now()
      ..speed = q.samples == 0 ? speed : q.speed * .75 + speed * .25;
    q.samples++;
    if (q.samples >= 2) q.failures = 0;
  }

  void failed(String host, bool audio) {
    final q = _quality(host, audio);
    q
      ..updated = _now()
      ..until = q.updated.add(
        Duration(minutes: 3 * (q.failures + 1).clamp(1, 3)),
      )
      ..failures = q.failures + 1
      ..probeSpeed = 0
      ..samples = 0;
  }

  void recordProbe(String host, double speed) {
    if (!speed.isFinite || speed <= 0) return;
    _quality(host, false)
      ..probeSpeed = speed
      ..updated = _now();
  }

  double score(String host, bool audio, {bool includeProbe = true}) {
    final q = _quality(host, audio);
    if (q.until?.isAfter(_now()) ?? false) return -1;
    if (q.samples >= 2) return q.speed;
    return includeProbe ? q.probeSpeed : 0;
  }
}

class _Quality {
  _Quality(this.updated);
  DateTime updated;
  DateTime? until;
  double speed = 0;
  double probeSpeed = 0;
  int samples = 0;
  int failures = 0;
}

/// Candidates belong to one representation only. Keep the API's exact
/// signed URLs, including their original query encoding.
class CdnTrack {
  CdnTrack(this.primary, Iterable<String> urls, {required this.adaptive})
    : urls = <String>{primary, ...urls.where(_valid)}.toList();

  final String primary;
  final List<String> urls;
  final bool adaptive;
  static bool _valid(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  List<String> order(
    CdnHistory history,
    bool audio, {
    bool smart = false,
    bool pinned = false,
  }) {
    final result = [...urls];
    double rank(String url) {
      final uri = Uri.parse(url);
      if (url != primary &&
          (uri.host.contains('.mcdn.') ||
              uri.queryParameters['os'] == 'mcdn' ||
              !uri.path.contains('/upgcxcode/'))) {
        return -2;
      }
      return history.score(uri.host, audio, includeProbe: smart);
    }

    // Preserve API order on ties and keep manual choices pinned.
    final pin = !adaptive || pinned;
    final ranked =
        result.skip(pin ? 1 : 0).map((url) => (url, rank(url))).toList()
          ..sort((a, b) {
            final byScore = b.$2.compareTo(a.$2);
            return byScore != 0
                ? byScore
                : result.indexOf(a.$1).compareTo(result.indexOf(b.$1));
          });
    return [if (pin) primary, for (final item in ranked) item.$1];
  }
}

class CdnRoutes {
  CdnRoutes(CdnTrack video, CdnTrack? audio, this.history, {bool smart = false})
    : _videos = video.order(history, false, smart: smart),
      _probeAllowed = smart && video.adaptive,
      _audios = audio?.order(history, true) ?? [];
  final CdnHistory history;
  final bool _probeAllowed;
  bool _opened = false;

  // Restrict active requests to normal HTTPS mirrors. Signed proxy, P2P,
  // redirect and custom addresses remain available to the normal player.
  List<Uri> probeCandidates() {
    if (!_probeAllowed || _opened || history.network != 'wifi') return [];
    final candidates = <String, Uri>{};
    for (final url in _videos) {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.port != 443 ||
          uri.userInfo.isNotEmpty ||
          !uri.path.startsWith('/upgcxcode/') ||
          !uri.host.startsWith('upos-') ||
          uri.host.contains('-302.') ||
          !(uri.host.endsWith('.bilivideo.com') ||
              uri.host.endsWith('.akamaized.net')) ||
          uri.queryParameters['os'] == 'mcdn') {
        continue;
      }
      final score = history.score(uri.host, false);
      if (score > 0) return [];
      if (score == 0) candidates[uri.host] ??= uri;
    }
    return candidates.values.take(2).toList();
  }

  void markOpened() => _opened = true;

  void updateRanking() {
    if (!_probeAllowed || _videos.length < 2) return;
    final ranked = CdnTrack(
      video,
      _videos,
      adaptive: true,
    ).order(history, false, smart: true, pinned: _opened);
    _videos.setAll(0, ranked);
  }

  final List<String> _videos, _audios;
  String get video => _videos.first;
  String? get audio => _audios.firstOrNull;

  String mediaUri(bool audioOnly) {
    final a = audio;
    if (a == null) return video;
    if (audioOnly) return a;
    return 'edl://!no_chapters;%${video.length}%$video;!new_stream;!no_chapters;%${a.length}%$a';
  }

  int _lastSample = -1;
  void observe(
    int second,
    double Function() readSpeed, {
    required bool audioOnly,
  }) {
    if (second < 1 || second % 5 != 0 || second == _lastSample) return;
    _lastSample = second;
    final host = Uri.parse(audioOnly ? audio! : video).host;
    if (!audioOnly && audio != null && Uri.parse(audio!).host != host) return;
    history.sample(host, audioOnly, readSpeed());
  }

  static bool networkError(String message) =>
      message.startsWith('Failed to open http') ||
      message.startsWith('Can not open external file http') ||
      message.startsWith('tcp: ffurl_read returned ') ||
      message.contains('HTTP error ') ||
      message.contains('Connection timed out') ||
      message.contains('Connection reset by peer') ||
      message.contains('Failed to resolve hostname');

  bool advance(String error, {required bool audioOnly, bool penalize = true}) {
    _opened = true;
    final a = audio;
    final audioFailed = audioOnly || (a != null && error.contains(a));
    final videoFailed = !audioOnly && error.contains(video);
    bool next(List<String> urls, bool sound, bool confirmed) {
      if (urls.isEmpty) return false;
      if (confirmed && penalize) {
        history.failed(Uri.parse(urls.first).host, sound);
      }
      if (urls.length < 2) return false;
      urls.removeAt(0);
      return true;
    }

    final v = !audioFailed && next(_videos, false, videoFailed || a == null);
    final switched = !videoFailed && next(_audios, true, audioFailed);
    return v || switched;
  }
}
