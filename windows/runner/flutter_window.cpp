#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {

// Sent to ourselves so the drag loop starts outside the Dart call.
constexpr UINT kStartDrag = WM_APP + 41;

// DWMWA_WINDOW_CORNER_PREFERENCE; ignored before Windows 11.
constexpr DWORD kCornerPreference = 33;

int IntArg(const flutter::EncodableMap& args, const char* key, int fallback) {
  auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) return fallback;
  if (const auto* v = std::get_if<int32_t>(&it->second)) return *v;
  return fallback;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "redline/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "shrink") {
      const auto* args =
          std::get_if<flutter::EncodableMap>(call.arguments());
      ShrinkToWidget(args ? *args : flutter::EncodableMap());
      result->Success();
    } else if (call.method_name() == "restore") {
      result->Success(RestoreFromWidget());
    } else if (call.method_name() == "drag") {
      ::PostMessage(GetHandle(), kStartDrag, 0, 0);
      result->Success();
    } else if (call.method_name() == "keepAwake") {
      // Lasts until it is turned off again or the app closes.
      const auto* on = std::get_if<bool>(call.arguments());
      ::SetThreadExecutionState(
          on && *on ? ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED
                    : ES_CONTINUOUS);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  window_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case kStartDrag: {
      ::ReleaseCapture();
      ::SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
      // Windows swallowed the button release; without it Flutter would think
      // the mouse is still down.
      if (flutter_controller_ && flutter_controller_->view()) {
        ::PostMessage(flutter_controller_->view()->GetNativeWindow(),
                      WM_LBUTTONUP, 0, 0);
      }
      return 0;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

// Borderless, always on top, and only as big as asked (logical pixels).
void FlutterWindow::ShrinkToWidget(const flutter::EncodableMap& args) {
  HWND hwnd = GetHandle();
  if (!hwnd || widget_mode_) return;
  widget_mode_ = true;
  before_.length = sizeof(before_);
  ::GetWindowPlacement(hwnd, &before_);
  before_style_ = ::GetWindowLongPtr(hwnd, GWL_STYLE);

  MONITORINFO mi = {sizeof(mi)};
  ::GetMonitorInfo(::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &mi);
  const double scale = ::GetDpiForWindow(hwnd) / 96.0;
  const int w = static_cast<int>(IntArg(args, "width", 330) * scale);
  const int h = static_cast<int>(IntArg(args, "height", 500) * scale);
  // Top right of this screen, unless the last spot is still on a screen.
  const int gap = static_cast<int>(16 * scale);
  int x = mi.rcWork.right - w - gap;
  int y = mi.rcWork.top + gap;
  const int saved_x = IntArg(args, "x", INT_MIN);
  const int saved_y = IntArg(args, "y", INT_MIN);
  if (saved_x != INT_MIN && saved_y != INT_MIN) {
    // The title strip must be reachable, or the widget could not be moved.
    RECT strip = {saved_x + w / 4, saved_y, saved_x + w * 3 / 4, saved_y + gap};
    if (::MonitorFromRect(&strip, MONITOR_DEFAULTTONULL)) {
      x = saved_x;
      y = saved_y;
    }
  }
  if (::IsZoomed(hwnd)) ::ShowWindow(hwnd, SW_RESTORE);
  ::SetWindowLongPtr(hwnd, GWL_STYLE, WS_POPUP | WS_VISIBLE | WS_CLIPCHILDREN);
  const int round = 2;
  ::DwmSetWindowAttribute(hwnd, kCornerPreference, &round, sizeof(round));
  ::SetWindowPos(hwnd, HWND_TOPMOST, x, y, w, h,
                 SWP_FRAMECHANGED | SWP_SHOWWINDOW);
}

// Puts the window back as it was. Returns where the widget stood.
flutter::EncodableValue FlutterWindow::RestoreFromWidget() {
  HWND hwnd = GetHandle();
  if (!hwnd || !widget_mode_) return flutter::EncodableValue();
  widget_mode_ = false;
  RECT r;
  ::GetWindowRect(hwnd, &r);
  ::SetWindowLongPtr(hwnd, GWL_STYLE, before_style_);
  const int round = 0;
  ::DwmSetWindowAttribute(hwnd, kCornerPreference, &round, sizeof(round));
  ::SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_FRAMECHANGED);
  ::SetWindowPlacement(hwnd, &before_);
  return flutter::EncodableValue(flutter::EncodableMap{
      {flutter::EncodableValue("x"), flutter::EncodableValue(int32_t{r.left})},
      {flutter::EncodableValue("y"), flutter::EncodableValue(int32_t{r.top})},
  });
}
