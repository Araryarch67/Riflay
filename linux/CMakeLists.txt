# Project-level configuration.
cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "riflay")
# The unique GTK application identifier for this application. See:
# https://wiki.gnome.org/HowDoI/ChooseApplicationID
set(APPLICATION_ID "dev.riflay.riflay")

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(SET CMP0063 NEW)

# Load bundled libraries from the lib/ directory relative to the binary.
set(CMAKE_INSTALL_RPATH "$ORIGIN/lib")

# Root filesystem for cross-building.
if(FLUTTER_TARGET_PLATFORM_SYSROOT)
  set(CMAKE_SYSROOT ${FLUTTER_TARGET_PLATFORM_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH ${CMAKE_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
  set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
endif()

# Define build configuration options.
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE "Debug" CACHE
    STRING "Flutter build mode" FORCE)
  set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
    "Debug" "Profile" "Release")
endif()

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_14)
  target_compile_options(${TARGET} PRIVATE -Wall -Werror)
  target_compile_options(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:-O3>")
  target_compile_definitions(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:NDEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# System-level dependencies.
find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK REQUIRED IMPORTED_TARGET gtk+-3.0)

# Application build; see runner/CMakeLists.txt.
add_subdirectory("runner")

# Optional YouTube Music sign-in window; see login_helper/CMakeLists.txt.
add_subdirectory("login_helper")
# Optional Spotify sign-in window; see spotify_helper/CMakeLists.txt.
add_subdirectory("spotify_helper")
# Audio plugins through Carla; see carla_bridge/riflay_carla.cc.
add_subdirectory("carla_bridge")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)

# Only the install-generated bundle's copy of the executable will launch
# correctly, since the resources must in the right relative locations. To avoid
# people trying to run the unbundled copy, put it in a subdirectory instead of
# the default top-level location.
set_target_properties(${BINARY_NAME}
  PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/intermediates_do_not_run"
)


# media_kit_libs_linux downloads mimalloc's source archive in CMake, once and
# without a retry, and stops the build when its MD5 doesn't match (GitHub's
# archive route returned 504 to CI for v1.2.18). A copy kept in the repository
# goes where the plugin looks first; with a matching MD5 it skips its download.
file(COPY "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/mimalloc/mimalloc-2.1.2.tar.gz"
  DESTINATION "${CMAKE_BINARY_DIR}")

# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)
# Riflay's own copy of two of the video plugin's sources (third_party/media_kit_video_linux/README.md).
if(TARGET media_kit_video_plugin)
  set(RIFLAY_VIDEO_SRC "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/media_kit_video_linux")
  get_target_property(RIFLAY_VIDEO_DIR media_kit_video_plugin SOURCE_DIR)
  get_target_property(RIFLAY_VIDEO_SOURCES media_kit_video_plugin SOURCES)
  list(TRANSFORM RIFLAY_VIDEO_SOURCES REPLACE "^(video_output|texture_gl)\\.cc$" "${RIFLAY_VIDEO_SRC}/\\1.cc")
  set_property(TARGET media_kit_video_plugin PROPERTY SOURCES "${RIFLAY_VIDEO_SOURCES}")
  target_include_directories(media_kit_video_plugin PRIVATE "${RIFLAY_VIDEO_DIR}")
endif()
# tray_manager still calls app_indicator_new, which newer libayatana-appindicator
# marks deprecated; with -Werror that warning would stop the build.
if(TARGET tray_manager_plugin)
  target_compile_options(tray_manager_plugin PRIVATE -Wno-deprecated-declarations)
  # Ubuntu's pkg-config file also names libayatana-indicator3 and libayatana-ido3, which the plugin never calls.
  # Arch's libayatana-appindicator comes without them, and the app then couldn't start there.
  target_link_options(tray_manager_plugin PRIVATE "LINKER:--as-needed")
endif()
# flutter_webrtc sets a global it never reads; newer clang warns about it.
if(TARGET flutter_webrtc_plugin)
  target_compile_options(flutter_webrtc_plugin PRIVATE -Wno-error)
endif()


# === Installation ===
# By default, "installing" just makes a relocatable bundle in the build
# directory.
set(BUILD_BUNDLE_DIR "${PROJECT_BINARY_DIR}/bundle")
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()

# Start with a clean build bundle directory every time.
install(CODE "
  file(REMOVE_RECURSE \"${BUILD_BUNDLE_DIR}/\")
  " COMPONENT Runtime)

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}/lib")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

# Installed here, after the bundle is wiped, rather than from login_helper/.
if(TARGET riflay_login)
  install(TARGETS riflay_login RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
    COMPONENT Runtime)
endif()
if(TARGET riflay_spotify)
  install(TARGETS riflay_spotify RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
    COMPONENT Runtime)
endif()
install(TARGETS riflay_carla LIBRARY DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

install(FILES "runner/riflay.png" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

foreach(bundled_library ${PLUGIN_BUNDLED_LIBRARIES})
  install(FILES "${bundled_library}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endforeach(bundled_library)

# Copy the native assets provided by the build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/linux/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
if(NOT CMAKE_BUILD_TYPE MATCHES "Debug")
  install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()

# Bundle the same extension host as Windows, compiled for the current Linux CPU.
find_package(Python3 REQUIRED COMPONENTS Interpreter)
file(GLOB_RECURSE SPOTIFLAC_SOURCES CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_SOURCE_DIR}/../tool/spotiflac_bridge/*.go"
  "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/spotiflac_backend/*.go")
set(SPOTIFLAC_HOST "${CMAKE_BINARY_DIR}/spotiflac_bridge")
add_custom_command(OUTPUT "${SPOTIFLAC_HOST}"
  COMMAND ${Python3_EXECUTABLE} "${CMAKE_CURRENT_SOURCE_DIR}/../tool/build_spotiflac.py"
    --target desktop --output "${SPOTIFLAC_HOST}"
  DEPENDS ${SPOTIFLAC_SOURCES} "${CMAKE_CURRENT_SOURCE_DIR}/../tool/build_spotiflac.py"
    "${CMAKE_CURRENT_SOURCE_DIR}/../tool/spotiflac_bridge/go.mod"
    "${CMAKE_CURRENT_SOURCE_DIR}/../tool/spotiflac_bridge/go.sum"
  VERBATIM)
add_custom_target(spotiflac_host ALL DEPENDS "${SPOTIFLAC_HOST}")
install(PROGRAMS "${SPOTIFLAC_HOST}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}/.." COMPONENT Runtime)
