#ifndef RUNNER_WINDOW_COVERED_H_
#define RUNNER_WINDOW_COVERED_H_

#include <flutter_linux/flutter_linux.h>

// Tells the app (lib/services/desktop_visibility.dart) when nobody can see the
// window though it is neither minimized nor hidden: on another workspace, under
// a fullscreen window, or with the screen off.
void window_covered_watch(GtkWindow* window, FlView* view);

#endif  // RUNNER_WINDOW_COVERED_H_
