#pragma once

#include <cstdint>

struct SoftwareFrame {
  int64_t width;
  int64_t height;
};

// Keep both dimensions within media_kit_video's fixed software buffer.
constexpr SoftwareFrame FitSoftwareFrame(int64_t width, int64_t height) {
  constexpr int64_t maxWidth = 1920;
  constexpr int64_t maxHeight = 1080;
  if (width <= 0 || height <= 0) return {0, 0};
  if (width <= maxWidth && height <= maxHeight) return {width, height};
  if (width * maxHeight >= height * maxWidth) {
    const auto h = (height * maxWidth + width / 2) / width;
    return {maxWidth, h > 0 ? h : 1};
  }
  const auto w = (width * maxHeight + height / 2) / height;
  return {w > 0 ? w : 1, maxHeight};
}

static_assert(FitSoftwareFrame(1728, 1080).width == 1728);
static_assert(FitSoftwareFrame(1920, 800).height == 800);
static_assert(FitSoftwareFrame(1080, 1920).width == 608);
static_assert(FitSoftwareFrame(3840, 1600).height == 800);
static_assert(FitSoftwareFrame(2560, 1600).width == 1728);
