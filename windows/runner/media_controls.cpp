#include <windows.h>
#include "media_controls.h"

#include <flutter/standard_method_codec.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Storage.Streams.h>
#include <chrono>

using namespace winrt::Windows::Media;
using namespace std::chrono;
using flutter::EncodableValue;
using Button = SystemMediaTransportControlsButton;
using Status = MediaPlaybackStatus;

namespace {
constexpr WPARAM kSeek = 100;
}

MediaControls::MediaControls(HWND window, flutter::BinaryMessenger* messenger)
    : channel_(messenger, "piliplus/windows_media",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler([this, window](const auto& call, auto result) {
    try {
      if (call.method_name() == "clear") {
        Disable();
      } else if (call.method_name() == "update") {
        const auto& args = std::get<flutter::EncodableMap>(*call.arguments());
        auto get = [&](const char* key) -> const EncodableValue& {
          return args.at(EncodableValue(key));
        };
        if (!controls_) Enable(window);
        const bool live = std::get<bool>(get("live"));
        controls_.IsNextEnabled(!live);
        controls_.IsPreviousEnabled(!live);
        controls_.IsFastForwardEnabled(!live);
        controls_.IsRewindEnabled(!live);
        if (args.count(EncodableValue("title"))) {
          auto display = controls_.DisplayUpdater();
          display.ClearAll();
          display.Type(MediaPlaybackType::Music);
          auto music = display.MusicProperties();
          music.Title(winrt::to_hstring(std::get<std::string>(get("title"))));
          music.Artist(winrt::to_hstring(std::get<std::string>(get("artist"))));
          display.Update();
        }
        SystemMediaTransportControlsTimelineProperties timeline;
        const auto end = milliseconds(get("duration").LongValue());
        timeline.EndTime(end);
        timeline.MaxSeekTime(end);
        timeline.Position(milliseconds(get("position").LongValue()));
        controls_.UpdateTimelineProperties(timeline);
        controls_.PlaybackRate(std::get<double>(get("speed")));
        controls_.PlaybackStatus(std::get<bool>(get("playing"))
                                     ? Status::Playing : Status::Paused);
      } else {
        result->NotImplemented();
        return;
      }
      result->Success();
    } catch (const winrt::hresult_error& error) {
      Disable();
      result->Error("smtc", winrt::to_string(error.message()));
    }
  });
}

void MediaControls::Enable(HWND window) {
  auto interop = winrt::get_activation_factory<SystemMediaTransportControls,
                                              ISystemMediaTransportControlsInterop>();
  winrt::check_hresult(interop->GetForWindow(
      window, winrt::guid_of<SystemMediaTransportControls>(),
      winrt::put_abi(controls_)));
  controls_.IsPlayEnabled(true);
  controls_.IsPauseEnabled(true);
  // WinRT callbacks can arrive off the Flutter platform thread.
  button_ = controls_.ButtonPressed([window](auto const&, auto const& args) {
    PostMessage(window, kCommand, static_cast<WPARAM>(args.Button()), 0);
  });
  seek_ = controls_.PlaybackPositionChangeRequested(
      [window](auto const&, auto const& args) {
        auto ms = duration_cast<milliseconds>(args.RequestedPlaybackPosition());
        PostMessage(window, kCommand, kSeek, static_cast<LPARAM>(ms.count()));
      });
  controls_.IsEnabled(true);
}

void MediaControls::Dispatch(WPARAM command, LPARAM value) {
  if (!controls_) return;
  if (command == kSeek) {
    channel_.InvokeMethod("seek", std::make_unique<EncodableValue>(
        static_cast<int64_t>(value)));
    return;
  }
  switch (static_cast<Button>(command)) {
    case Button::Play: channel_.InvokeMethod("play", nullptr); break;
    case Button::Pause: channel_.InvokeMethod("pause", nullptr); break;
    case Button::Next: channel_.InvokeMethod("next", nullptr); break;
    case Button::Previous: channel_.InvokeMethod("previous", nullptr); break;
    case Button::FastForward: channel_.InvokeMethod("forward", nullptr); break;
    case Button::Rewind: channel_.InvokeMethod("rewind", nullptr); break;
    default: break;
  }
}

void MediaControls::Disable() noexcept {
  if (!controls_) return;
  controls_.ButtonPressed(button_);
  controls_.PlaybackPositionChangeRequested(seek_);
  try {
    controls_.PlaybackStatus(Status::Closed);
    controls_.IsEnabled(false);
    controls_.DisplayUpdater().ClearAll();
  } catch (const winrt::hresult_error&) {
    // The window may already have been destroyed.
  }
  controls_ = nullptr;
}

MediaControls::~MediaControls() {
  channel_.SetMethodCallHandler(nullptr);
  Disable();
}
