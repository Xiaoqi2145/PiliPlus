import 'dart:math' show max, min;

import 'package:nativeapi/nativeapi.dart';

/// 以长边记忆大小，切换视频时按新比例计算另一边。
({Rectangle bounds, Size minimum}) desktopPipLayout({
  required Rectangle anchor,
  required Rectangle? workArea,
  required double aspect,
  required Object? savedLongSide,
}) {
  final vertical = aspect < 1;
  final ratio = vertical ? 1 / aspect : aspect;
  final area = workArea != null && workArea.width > 0 && workArea.height > 0
      ? workArea
      : null;
  final limit = area == null
      ? double.infinity
      : vertical
      ? min(area.height, area.width * ratio)
      : min(area.width, area.height * ratio);
  final minimum = min(160 * ratio, limit);
  final preferred =
      savedLongSide is num && savedLongSide.isFinite && savedLongSide > 0
      ? savedLongSide.toDouble()
      : 280 * ratio;
  Size size(double long) => Size(
    width: vertical ? long / ratio : long,
    height: vertical ? long : long / ratio,
  );
  final target = size(preferred.clamp(minimum, limit));
  return (
    minimum: size(minimum),
    bounds: Rectangle(
      x: area == null
          ? anchor.x
          : anchor.x.clamp(
              area.x,
              area.x + max(0.0, area.width - target.width),
            ),
      y: area == null
          ? anchor.y
          : anchor.y.clamp(
              area.y,
              area.y + max(0.0, area.height - target.height),
            ),
      width: target.width,
      height: target.height,
    ),
  );
}
