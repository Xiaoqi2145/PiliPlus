#pragma once

#include <flutter/method_channel.h>
#include <winrt/Windows.Media.h>

class MediaControls {
 public:
  static constexpr UINT kCommand = WM_APP + 102;
  MediaControls(HWND window, flutter::BinaryMessenger* messenger);
  ~MediaControls();
  void Dispatch(WPARAM command, LPARAM value);

 private:
  void Enable(HWND window);
  void Disable() noexcept;

  flutter::MethodChannel<flutter::EncodableValue> channel_;
  winrt::Windows::Media::SystemMediaTransportControls controls_{nullptr};
  winrt::event_token button_{};
  winrt::event_token seek_{};
};
