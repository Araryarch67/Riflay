#ifndef RUNNER_GLOBAL_HOTKEYS_H_
#define RUNNER_GLOBAL_HOTKEYS_H_

#include <flutter_linux/flutter_linux.h>

// "riflay/global_hotkeys" on X11: keys grabbed on the root window
// (lib/platform/global_hotkeys_io.dart). A Wayland session has no such grabs;
// lib/platform/linux_hotkeys.dart asks its compositor instead.
void global_hotkeys_register(FlView* view);

#endif  // RUNNER_GLOBAL_HOTKEYS_H_
