#include "../windows/runner/interactive_resize.h"

#include <cassert>
#include <cstdio>

static int count = 0;
static LPARAM last_size = 0;

static LRESULT CALLBACK Record(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
  if (msg == WM_SIZE) {
    ++count;
    last_size = lp;
  }
  return DefWindowProc(hwnd, msg, wp, lp);
}

int main() {
  WNDCLASS wc{};
  wc.lpfnWndProc = Record;
  wc.hInstance = GetModuleHandle(nullptr);
  wc.lpszClassName = TEXT("PiliResizeTest");
  assert(RegisterClass(&wc));
  HWND view = CreateWindow(wc.lpszClassName, nullptr, WS_POPUP, 0, 0, 400,
                           400, nullptr, nullptr, wc.hInstance, nullptr);
  assert(view);
  InteractiveResize resize;
  count = 0;
  resize.Begin(view);
  for (int i = 1; i <= 100; ++i) {
    SetWindowPos(view, nullptr, 0, 0, 400 + i, 400, SWP_NOZORDER | SWP_NOACTIVATE);
  }
  assert(count == 0);
  RECT rect{};
  GetClientRect(view, &rect);
  assert(rect.right == 500);
  const auto deadline = GetTickCount64() + 1000;
  while (!count && GetTickCount64() < deadline) {
    MSG msg;
    if (PeekMessage(&msg, nullptr, 0, 0, PM_REMOVE)) {
      DispatchMessage(&msg);
    } else {
      Sleep(1);
    }
  }
  assert(count == 1 && last_size == MAKELPARAM(500, 400));
  SendMessage(view, WM_SIZE, SIZE_RESTORED, MAKELPARAM(520, 420));
  resize.End();
  assert(count == 2 && last_size == MAKELPARAM(520, 420));
  SendMessage(view, WM_SIZE, SIZE_RESTORED, MAKELPARAM(700, 500));
  assert(count == 3 && last_size == MAKELPARAM(700, 500));
  resize.Begin(view);
  SendMessage(view, WM_SIZE, SIZE_RESTORED, MAKELPARAM(540, 440));
  SendMessage(view, WM_SIZE, SIZE_MINIMIZED, 0);
  resize.End();
  assert(count == 4 && last_size == 0);
  resize.Begin(view);
  SendMessage(view, WM_SIZE, SIZE_RESTORED, MAKELPARAM(560, 460));
  DestroyWindow(view);
  resize.End();
  assert(count == 4);
  puts("PASS: 100 sizes coalesced, final flush, normal resize, minimize, destroy");
}
