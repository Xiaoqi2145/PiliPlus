import 'package:flutter/gestures.dart' show DoubleTapGestureRecognizer;

class ImageDoubleTapGestureRecognizer extends DoubleTapGestureRecognizer {
  ImageDoubleTapGestureRecognizer({
    super.debugOwner,
    super.supportedDevices,
    super.allowedButtonsFilter,
  });

  Duration timeStamp = .zero;

  void markDoubleTap() {
    timeStamp = Duration(milliseconds: DateTime.now().millisecondsSinceEpoch);
  }
}
