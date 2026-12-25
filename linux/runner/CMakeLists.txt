cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
add_executable(${BINARY_NAME}
  "main.cc"
  "my_application.cc"
  "global_hotkeys.cc"
  "native_video.cc"
  "window_covered.cc"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

apply_standard_settings(${BINARY_NAME})

add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Before Flutter's library, which exports an unwinder of its own: LuaJIT (mpv's built-in scripts) picked that one up,
# and the first Lua error in a script crashed the app.
target_link_options(${BINARY_NAME} PRIVATE
  "LINKER:--push-state,--no-as-needed,-lgcc_s,--pop-state")
target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)
pkg_check_modules(NATIVE_VIDEO_MPV REQUIRED IMPORTED_TARGET mpv)
pkg_check_modules(NATIVE_VIDEO_EPOXY REQUIRED IMPORTED_TARGET epoxy)
target_link_libraries(${BINARY_NAME} PRIVATE
  PkgConfig::NATIVE_VIDEO_MPV PkgConfig::NATIVE_VIDEO_EPOXY)

# Global hotkeys on X11 (global_hotkeys.cc); GTK's own development files bring it along.
pkg_check_modules(HOTKEYS_X11 REQUIRED IMPORTED_TARGET x11)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::HOTKEYS_X11)

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
