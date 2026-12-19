#pragma once

#include <windows.h>
#include <commctrl.h>

// Keep the native view sized to its parent. Flutter waits for a raster frame
// in WM_SIZE, so deliver only the latest metrics outside the host's WM_SIZE.
class InteractiveResize {
 public:
  void Begin(HWND view) {
    if (!view_ && view && SetWindowSubclass(view, Filter, Id(), 0)) {
      view_ = view;
    }
  }

  void End() {
    if (!view_) return;
    HWND view = view_;
    RemoveWindowSubclass(view, Filter, Id());
    view_ = nullptr;
    if (pending_) {
      Cancel(view);
      SendMessage(view, WM_SIZE, SIZE_RESTORED, size_);
    }
  }

 private:
  UINT_PTR Id() { return reinterpret_cast<UINT_PTR>(this); }

  void Cancel(HWND view) {
    KillTimer(view, Id());
    pending_ = false;
  }

  static LRESULT CALLBACK Filter(HWND view, UINT message, WPARAM wp, LPARAM lp,
                                 UINT_PTR id, DWORD_PTR) {
    auto& self = *reinterpret_cast<InteractiveResize*>(id);
    if (message == WM_SIZE) {
      if (wp == SIZE_RESTORED && LOWORD(lp) && HIWORD(lp)) {
        // Don't restart the timer: a continuous drag needs intermediate frames.
        if (self.pending_ || SetTimer(view, id, 16, nullptr)) {
          self.pending_ = true;
          self.size_ = lp;
          return 0;
        }
      } else if (self.pending_) {
        self.Cancel(view);
      }
    } else if (message == WM_TIMER && wp == id && self.pending_) {
      self.Cancel(view);
      return DefSubclassProc(view, WM_SIZE, SIZE_RESTORED, self.size_);
    } else if (message == WM_NCDESTROY) {
      if (self.pending_) self.Cancel(view);
      RemoveWindowSubclass(view, Filter, id);
      self.view_ = nullptr;
    }
    return DefSubclassProc(view, message, wp, lp);
  }

  HWND view_ = nullptr;
  LPARAM size_ = 0;
  bool pending_ = false;
};
