#include "window_covered.h"

#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/gdkwayland.h>
#endif

namespace {

// How often to look, and how long without a paint before asking for one.
constexpr guint kTickMs = 500;
constexpr gint64 kQuietUs = 1000 * 1000;

// A Wayland compositor asks for the next frame only while the window shows, and
// GTK paints nothing until it does. So a paint that was asked for and doesn't
// come means the window can't be seen; it comes as soon as the window can.
struct Watch {
  GtkWidget* window;
  FlMethodChannel* channel;
  GdkFrameClock* clock = nullptr;
  gint64 painted = 0;
  // Looks since a paint was asked for; -1 when none was.
  int waiting = -1;
  bool covered = false;
  guint timer = 0;
};

void tell(Watch* w, bool covered) {
  if (w->covered == covered) return;
  w->covered = covered;
  g_autoptr(FlValue) value = fl_value_new_bool(covered);
  fl_method_channel_invoke_method(w->channel, "covered", value, nullptr,
                                  nullptr, nullptr);
}

gboolean tick(gpointer data) {
  auto* w = static_cast<Watch*>(data);
  if (w->waiting >= 0) {
    // Two looks, half a second apart: one alone can follow a stall of our own.
    if (++w->waiting < 2) return G_SOURCE_CONTINUE;
    tell(w, true);
    w->timer = 0;  // The paint that is still due starts it again.
    return G_SOURCE_REMOVE;
  }
  if (g_get_monotonic_time() - w->painted >= kQuietUs) {
    w->waiting = 0;
    gtk_widget_queue_draw_area(w->window, 0, 0, 1, 1);
  }
  return G_SOURCE_CONTINUE;
}

void after_paint(GdkFrameClock*, gpointer data) {
  auto* w = static_cast<Watch*>(data);
  w->painted = g_get_monotonic_time();
  w->waiting = -1;
  tell(w, false);
  if (w->timer == 0) w->timer = g_timeout_add(kTickMs, tick, w);
}

void unmapped(GtkWidget*, gpointer data) {
  auto* w = static_cast<Watch*>(data);
  g_clear_handle_id(&w->timer, g_source_remove);
  if (w->clock != nullptr) {
    g_signal_handlers_disconnect_by_data(w->clock, w);
    g_clear_object(&w->clock);
  }
  w->waiting = -1;
  // Hidden and minimized are told apart from this (window_manager's events).
  tell(w, false);
}

void mapped(GtkWidget* window, gpointer data) {
  auto* w = static_cast<Watch*>(data);
  unmapped(window, data);
  GdkFrameClock* clock = gtk_widget_get_frame_clock(window);
  if (clock == nullptr) return;
  w->clock = GDK_FRAME_CLOCK(g_object_ref(clock));
  g_signal_connect(clock, "after-paint", G_CALLBACK(after_paint), w);
}

}  // namespace

void window_covered_watch(GtkWindow* window, FlView* view) {
#ifdef GDK_WINDOWING_WAYLAND
  if (!GDK_IS_WAYLAND_DISPLAY(gtk_widget_get_display(GTK_WIDGET(window)))) {
    return;
  }
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  // Both live as long as the process: the window's end is the app's
  // (window_destroyed_cb).
  auto* w = new Watch{GTK_WIDGET(window),
                      fl_method_channel_new(
                          fl_engine_get_binary_messenger(fl_view_get_engine(view)),
                          "riflay/window_covered", FL_METHOD_CODEC(codec))};
  g_signal_connect(window, "map", G_CALLBACK(mapped), w);
  g_signal_connect(window, "unmap", G_CALLBACK(unmapped), w);
  if (gtk_widget_get_mapped(GTK_WIDGET(window))) mapped(GTK_WIDGET(window), w);
#endif
}
