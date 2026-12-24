#include "flutter_window.h"

#include <optional>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <limits>
#include <string>
#include <variant>

#include "flutter/generated_plugin_registrant.h"

namespace {
bool SetZeroDwordFormat(UINT format) {
  HGLOBAL marker = GlobalAlloc(GHND, sizeof(DWORD));
  if (!marker) return false;
  if (!SetClipboardData(format, marker)) {
    GlobalFree(marker);
    return false;
  }
  return true;
}

// Set Windows history/sync exclusion formats before publishing the password, in
// one clipboard transaction. Never fall back to a normal copy on failure.
bool SetPassword(HWND window, const std::string& text, DWORD* sequence) {
  if (text.empty() || text.size() > static_cast<size_t>(std::numeric_limits<int>::max()) ||
      text.find('\0') != std::string::npos) return false;
  const auto exclude = RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
  const auto allow_history = RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
  const auto allow_cloud = RegisterClipboardFormatW(L"CanUploadToCloudClipboard");
  const int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
      text.data(), static_cast<int>(text.size()), nullptr, 0);
  if (!exclude || !allow_history || !allow_cloud || !count) return false;
  const SIZE_T bytes = (static_cast<SIZE_T>(count) + 1) * sizeof(wchar_t);
  HGLOBAL data = GlobalAlloc(GHND, bytes);
  if (!data) return false;
  auto* dst = static_cast<wchar_t*>(GlobalLock(data));
  if (!dst) {
    GlobalFree(data);
    return false;
  }
  const int written = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
      text.data(), static_cast<int>(text.size()), dst, count);
  GlobalUnlock(data);
  bool ok = false;
  if (written == count && OpenClipboard(window)) {
    if (EmptyClipboard() &&
        SetZeroDwordFormat(exclude) &&
        SetZeroDwordFormat(allow_history) &&
        SetZeroDwordFormat(allow_cloud)) {
      ok = SetClipboardData(CF_UNICODETEXT, data) != nullptr;
      if (ok) *sequence = GetClipboardSequenceNumber();
    }
    CloseClipboard();
  }
  if (!ok) {
    if (void* failed = GlobalLock(data)) {
      SecureZeroMemory(failed, bytes);
      GlobalUnlock(data);
    }
    GlobalFree(data);
  }
  return ok;
}

bool ClearPassword(HWND window, DWORD sequence) {
  if (!OpenClipboard(window)) return false;
  const bool same = GetClipboardOwner() == window &&
                    GetClipboardSequenceNumber() == sequence;
  const bool ok = !same || EmptyClipboard();
  CloseClipboard();
  return ok;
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

  flutter::MethodChannel<flutter::EncodableValue> clipboard(
      flutter_controller_->engine()->messenger(), "clavis/credential_clipboard",
      &flutter::StandardMethodCodec::GetInstance());
  clipboard.SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "copy") {
      const auto* text = std::get_if<std::string>(call.arguments());
      DWORD sequence = 0;
      if (text && SetPassword(GetHandle(), *text, &sequence)) {
        password_sequence_ = sequence;
        result->Success(flutter::EncodableValue(static_cast<int64_t>(sequence)));
      } else {
        result->Error("clipboard", "Password copy unavailable");
      }
    } else if (call.method_name() == "clear") {
      const auto* token = call.arguments();
      if (token && password_sequence_ && token->TryGetLongValue() == static_cast<int64_t>(*password_sequence_)) {
        if (!ClearPassword(GetHandle(), *password_sequence_)) {
          result->Error("clipboard", "Clipboard busy");
          return;
        }
        password_sequence_.reset();
      }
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
  if (password_sequence_) {
    for (int attempt = 0; attempt < 5; ++attempt) {
      if (ClearPassword(GetHandle(), *password_sequence_)) break;
      Sleep(20);
    }
    password_sequence_.reset();
  }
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
    case WM_FONTCHANGE:
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
