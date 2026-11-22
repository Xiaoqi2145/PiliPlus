import 'package:PiliPlus/services/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a pause superseded by play does not abandon the new focus', () {
    expect(
      shouldApplyAudioFocusRequest(requestGeneration: 1, latestGeneration: 2),
      isFalse,
    );
  });

  test('the latest focus request still runs', () {
    expect(
      shouldApplyAudioFocusRequest(requestGeneration: 2, latestGeneration: 2),
      isTrue,
    );
  });

  test('an in-flight completion focus release never owns a new play', () {
    var latest = 1;
    final completionRelease = latest;
    latest += 1;
    final nextPlay = latest;

    expect(
      shouldApplyAudioFocusRequest(
        requestGeneration: completionRelease,
        latestGeneration: latest,
      ),
      isFalse,
    );
    expect(
      shouldApplyAudioFocusRequest(
        requestGeneration: nextPlay,
        latestGeneration: latest,
      ),
      isTrue,
    );
  });
}
