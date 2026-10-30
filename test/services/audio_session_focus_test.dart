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
}
