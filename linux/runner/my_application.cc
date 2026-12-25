#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <unistd.h>

#include <cstdio>

#include "flutter/generated_plugin_registrant.h"
#include "global_hotkeys.h"
#include "native_video.h"
#include "window_covered.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// The window is closed for good, and what had to be saved is saved
// (SystemTray.quit, didRequestAppExit). Ends here, before Flutter shuts Dart
// down under mpv's threads: one of them calling back into Dart after that
// aborts the app.
static void window_destroyed_cb(GtkWidget*, gpointer) {
  fflush(nullptr);
  _exit(0);
}

// "riflay/window": setBackdrop, the colour behind Flutter's drawing as ARGB
// (lib/services/window_redraw.dart).
static void window_method_cb(FlMethodChannel*, FlMethodCall* call,
                             gpointer data) {
  FlValue* args = fl_method_call_get_args(call);
  if (g_strcmp0(fl_method_call_get_name(call), "setBackdrop") != 0 ||
      fl_value_get_type(args) != FL_VALUE_TYPE_INT) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  const int64_t argb = fl_value_get_int(args);
  const auto part = [argb](int shift) { return ((argb >> shift) & 255) / 255.0; };
  const GdkRGBA color = {part(16), part(8), part(0), part(24)};
  fl_view_set_background_color(FL_VIEW(data), &color);
  gtk_widget_queue_draw(GTK_WIDGET(data));
  fl_method_call_respond_success(call, nullptr, nullptr);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  g_signal_connect(window, "destroy", G_CALLBACK(window_destroyed_cb), nullptr);

  // The app draws its own title bar (lib/ui/widgets/title_bar.dart), so the
  // window is created undecorated: no GTK header bar or server-side frame.
  gtk_window_set_title(window, "Riflay");
  gtk_window_set_decorated(window, FALSE);

  // GTK themes can still paint around a transparent client surface. The
  // intro and the app both draw their own chrome, including resize handles.
  GtkStyleContext* style = gtk_widget_get_style_context(GTK_WIDGET(window));
  gtk_style_context_add_class(style, "riflay-window");
  GdkScreen* screen = gtk_window_get_screen(window);
  g_autoptr(GtkCssProvider) chrome = gtk_css_provider_new();
  gtk_css_provider_load_from_data(
      chrome,
      "window.riflay-window, window.riflay-window decoration {"
      "  background: transparent; border: none; box-shadow: none; margin: 0;"
      "}", -1, nullptr);
  gtk_style_context_add_provider_for_screen(
      screen, GTK_STYLE_PROVIDER(chrome),
      GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

  gtk_window_set_default_size(window, 1280, 800);

  // An alpha channel, so Settings › Appearance › Window opacity can let the
  // desktop show through (and a compositor blur it). The app paints its own
  // background, opaque unless that setting is below 100%.
  GdkVisual* rgba = gdk_screen_get_rgba_visual(screen);
  if (rgba != nullptr && gdk_screen_is_composited(screen)) {
    gtk_widget_set_visual(GTK_WIDGET(window), rgba);
    gtk_widget_set_app_paintable(GTK_WIDGET(window), TRUE);
  }

  // App icon, installed next to the bundle's other data (linux/CMakeLists.txt).
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe != nullptr) {
    g_autofree gchar* dir = g_path_get_dirname(exe);
    g_autofree gchar* icon =
        g_build_filename(dir, "data", "riflay.png", nullptr);
    gtk_window_set_icon_from_file(window, icon, nullptr);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  // Skia rather than Impeller: on an Intel laptop's GPU a scrolling Home took
  // Impeller 38-50 ms a frame, Skia 20 (measured on Flutter 3.50.3).
  fl_dart_project_set_enable_impeller(project, FALSE);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Transparent for the intro; the app sets its own colour after it.
  gdk_rgba_parse(&background_color, "#00000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), native_video_wrap(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "riflay/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, window_method_cb, view,
                                            nullptr);
  // The channel lives as long as the view.
  g_object_set_data_full(G_OBJECT(view), "riflay-window-channel", channel,
                         g_object_unref);
  global_hotkeys_register(view);
  window_covered_watch(window, view);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
  window_destroyed_cb(nullptr, nullptr);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // The program name is the application ID, so GTK and desktop environments
  // match the running app to its .desktop file.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
