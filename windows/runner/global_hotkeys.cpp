#include "global_hotkeys.h"

#include <flutter/standard_method_codec.h>

#include <string>

namespace {

std::optional<int> ReadIntArg(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(std::string(key)));
  if (it == map.end()) return std::nullopt;
  if (const auto* v32 = std::get_if<int32_t>(&it->second)) return *v32;
  if (const auto* v64 = std::get_if<int64_t>(&it->second)) return static_cast<int>(*v64);
  return std::nullopt;
}

}  // namespace

GlobalHotkeys::GlobalHotkeys(flutter::BinaryMessenger* messenger, HWND hwnd) : hwnd_(hwnd) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "riflay/global_hotkeys", &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto& method = call.method_name();
    if (method == "isSupported") {
      return result->Success(flutter::EncodableValue(true));
    }
    if (method == "register") {
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!args) return result->Error("bad-args", "Map expected");
      auto id = ReadIntArg(*args, "id");
      auto key_code = ReadIntArg(*args, "keyCode");
      auto modifiers = ReadIntArg(*args, "modifiers");
      if (!id || !key_code || !modifiers) {
        return result->Error("bad-args", "id, keyCode and modifiers are required");
      }
      if (registered_ids_.count(*id) > 0) {
        UnregisterHotKey(hwnd_, *id);
        registered_ids_.erase(*id);
      }
      // Shared modifier bitmask matches MOD_ALT (1) | MOD_CONTROL (2) | MOD_SHIFT (4) | MOD_WIN (8).
      const UINT fs_mods = static_cast<UINT>(*modifiers & 0x0F) | MOD_NOREPEAT;
      const bool ok = RegisterHotKey(hwnd_, *id, fs_mods, static_cast<UINT>(*key_code)) != FALSE;
      if (ok) registered_ids_.insert(*id);
      return result->Success(flutter::EncodableValue(ok));
    }
    if (method == "unregister") {
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!args) return result->Error("bad-args", "Map expected");
      auto id = ReadIntArg(*args, "id");
      if (!id) return result->Error("bad-args", "id is required");
      if (registered_ids_.erase(*id) > 0) {
        UnregisterHotKey(hwnd_, *id);
      }
      return result->Success();
    }
    if (method == "unregisterAll") {
      UnregisterAll();
      return result->Success();
    }
    result->NotImplemented();
  });
}

GlobalHotkeys::~GlobalHotkeys() {
  UnregisterAll();
}

bool GlobalHotkeys::HandleMessage(UINT message, WPARAM wparam, LPARAM /*lparam*/) {
  if (message != WM_HOTKEY) return false;
  const int id = static_cast<int>(wparam);
  if (registered_ids_.count(id) == 0) return false;
  if (channel_) {
    channel_->InvokeMethod("onHotkey", std::make_unique<flutter::EncodableValue>(id));
  }
  return true;
}

void GlobalHotkeys::UnregisterAll() {
  for (int id : registered_ids_) {
    UnregisterHotKey(hwnd_, id);
  }
  registered_ids_.clear();
}
