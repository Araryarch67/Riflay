#ifndef RUNNER_GLOBAL_HOTKEYS_H_
#define RUNNER_GLOBAL_HOTKEYS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <unordered_set>

// "riflay/global_hotkeys": system-wide hotkeys via Win32 RegisterHotKey / WM_HOTKEY.
// Keeps working while Riflay is minimized to the system tray because the hidden HWND still receives WM_HOTKEY.
class GlobalHotkeys {
 public:
  GlobalHotkeys(flutter::BinaryMessenger* messenger, HWND hwnd);
  ~GlobalHotkeys();

  GlobalHotkeys(const GlobalHotkeys&) = delete;
  GlobalHotkeys& operator=(const GlobalHotkeys&) = delete;

  // Returns true if |message| was a WM_HOTKEY owned by this manager.
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  void UnregisterAll();

  HWND hwnd_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unordered_set<int> registered_ids_;
};

#endif  // RUNNER_GLOBAL_HOTKEYS_H_
