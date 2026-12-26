enum BottomControlType {
  playOrPause,
  skip,
  time,
  episode,
  fit,
  subtitle,
  speed,
  fullscreen,
  viewPoints,
  superResolution,
  dmChart,
  qa,
  aiTranslate,
}

List<BottomControlType> rightBottomControls({
  required double playerWidth,
  required bool isFullScreen,
  required bool isDesktopPip,
  required bool isFileSource,
  required bool showDmChart,
  required bool isAnim,
  required bool showViewPoints,
  required bool anySeason,
}) {
  final expanded = isFullScreen || isDesktopPip || playerWidth >= 500;
  return [
    if (!isFileSource && showDmChart) .dmChart,
    if (isAnim) .superResolution,
    if (showViewPoints) .viewPoints,
    if (isFileSource || anySeason) .episode,
    if (expanded) .fit,
    if (!isFileSource) .aiTranslate,
    .subtitle,
    .speed,
    if (!isFileSource && expanded) .qa,
    if (!isDesktopPip) .fullscreen,
  ];
}
