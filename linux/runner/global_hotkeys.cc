#include "global_hotkeys.h"

#include <gdk/gdk.h>

#ifdef GDK_WINDOWING_X11
#include <X11/Xlib.h>
#include <gdk/gdkx.h>
#endif

#include <cstdint>
#include <map>

namespace {

FlMethodChannel* channel = nullptr;

#ifdef GDK_WINDOWING_X11

struct Grab {
  KeyCode key;
  unsigned int modifiers;
  bool down;
};

std::map<int64_t, Grab> grabs;

// Caps Lock and Num Lock count as modifiers: a grab without them would not
// answer while either is on.
constexpr unsigned int kLocks[] = {0, LockMask, Mod2Mask, LockMask | Mod2Mask};
constexpr unsigned int kModifiers =
    ShiftMask | ControlMask | Mod1Mask | Mod4Mask;

Display* x_display() {
  GdkDisplay* display = gdk_display_get_default();
  return GDK_IS_X11_DISPLAY(display) ? gdk_x11_display_get_xdisplay(display)
                                     : nullptr;
}

void release(const Grab& grab) {
  Display* display = x_display();
  gdk_x11_display_error_trap_push(gdk_display_get_default());
  for (const unsigned int locks : kLocks) {
    XUngrabKey(display, grab.key, grab.modifiers | locks,
               DefaultRootWindow(display));
  }
  gdk_x11_display_error_trap_pop_ignored(gdk_display_get_default());
}

void drop(int64_t id) {
  const auto it = grabs.find(id);
  if (it == grabs.end()) return;
  release(it->second);
  grabs.erase(it);
}

// The shared bits: 1 = Alt, 2 = Ctrl, 4 = Shift, 8 = Super.
unsigned int x_modifiers(int64_t bits) {
  return (bits & 1 ? Mod1Mask : 0) | (bits & 2 ? ControlMask : 0) |
         (bits & 4 ? ShiftMask : 0) | (bits & 8 ? Mod4Mask : 0);
}

bool grab(int64_t id, int64_t keysym, int64_t bits) {
  Display* display = x_display();
  if (display == nullptr) return false;
  drop(id);
  const KeyCode key = XKeysymToKeycode(display, static_cast<KeySym>(keysym));
  if (key == 0) return false;
  const Grab wanted = {key, x_modifiers(bits), false};
  gdk_x11_display_error_trap_push(gdk_display_get_default());
  for (const unsigned int locks : kLocks) {
    XGrabKey(display, key, wanted.modifiers | locks, DefaultRootWindow(display),
             False, GrabModeAsync, GrabModeAsync);
  }
  // BadAccess: another program holds these keys.
  if (gdk_x11_display_error_trap_pop(gdk_display_get_default()) != 0) {
    release(wanted);
    return false;
  }
  grabs[id] = wanted;
  return true;
}

// A held key repeats as release and press pairs with the same time.
bool repeats(XEvent* release) {
  if (XEventsQueued(release->xkey.display, QueuedAfterReading) == 0) {
    return false;
  }
  XEvent next;
  XPeekEvent(release->xkey.display, &next);
  return next.type == KeyPress && next.xkey.keycode == release->xkey.keycode &&
         next.xkey.time == release->xkey.time;
}

GdkFilterReturn on_event(GdkXEvent* raw, GdkEvent*, gpointer) {
  XEvent* event = static_cast<XEvent*>(raw);
  if ((event->type != KeyPress && event->type != KeyRelease) ||
      event->xkey.window != DefaultRootWindow(event->xkey.display)) {
    return GDK_FILTER_CONTINUE;
  }
  for (auto& entry : grabs) {
    const int64_t id = entry.first;
    Grab& grab = entry.second;
    if (event->xkey.keycode != grab.key) continue;
    if (event->type == KeyRelease) {
      // Whatever modifiers are still down by then.
      if (!repeats(event)) grab.down = false;
      continue;
    }
    if ((event->xkey.state & kModifiers) != grab.modifiers) continue;
    // Once per press, as on Windows.
    if (!grab.down) {
      grab.down = true;
      g_autoptr(FlValue) argument = fl_value_new_int(id);
      fl_method_channel_invoke_method(channel, "onHotkey", argument, nullptr,
                                      nullptr, nullptr);
    }
    return GDK_FILTER_REMOVE;
  }
  return GDK_FILTER_CONTINUE;
}

bool supported() { return x_display() != nullptr; }

#else

bool supported() { return false; }
bool grab(int64_t, int64_t, int64_t) { return false; }
void drop(int64_t) {}

#endif

int64_t int_arg(FlValue* args, const char* name) {
  FlValue* value = args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP
                       ? fl_value_lookup_string(args, name)
                       : nullptr;
  return value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_INT
             ? fl_value_get_int(value)
             : 0;
}

void on_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  if (g_strcmp0(method, "isSupported") == 0) {
    g_autoptr(FlValue) result = fl_value_new_bool(supported());
    fl_method_call_respond_success(call, result, nullptr);
  } else if (g_strcmp0(method, "register") == 0) {
    g_autoptr(FlValue) result =
        fl_value_new_bool(grab(int_arg(args, "id"), int_arg(args, "keyCode"),
                               int_arg(args, "modifiers")));
    fl_method_call_respond_success(call, result, nullptr);
  } else if (g_strcmp0(method, "unregister") == 0) {
    drop(int_arg(args, "id"));
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else if (g_strcmp0(method, "unregisterAll") == 0) {
#ifdef GDK_WINDOWING_X11
    while (!grabs.empty()) drop(grabs.begin()->first);
#endif
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

}  // namespace

void global_hotkeys_register(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "riflay/global_hotkeys", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, on_call, nullptr, nullptr);
#ifdef GDK_WINDOWING_X11
  if (supported()) gdk_window_add_filter(nullptr, on_event, nullptr);
#endif
}
