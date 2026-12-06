#!/usr/bin/env bash
# Packages the release bundle as an AppImage that runs on most distros: it
# carries libmpv and the FFmpeg libraries it needs; GTK, OpenGL and the
# display/sound libraries come from the system.
# Usage: linux/packaging/build_appimage.sh <output.AppImage>
# Needs: a release build, libmpv installed, and linuxdeploy + appimagetool
# (downloaded here when missing).
set -euo pipefail
cd "$(dirname "$0")/../.."
out=$(realpath -m "$1")
bundle=build/linux/x64/release/bundle
tools=build/appimage-tools
appdir=build/Riflay.AppDir
export APPIMAGE_EXTRACT_AND_RUN=1 # no FUSE on CI runners

mkdir -p "$tools"
fetch() { [ -x "$tools/$1" ] || { python3 tool/download_release_asset.py "$2" "$tools/$1" && chmod +x "$tools/$1"; }; }
fetch linuxdeploy https://github.com/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-x86_64.AppImage
fetch appimagetool https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
# appimagetool otherwise downloads this internally through the same failing release URL route.
fetch runtime-x86_64 https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64

libmpv=$(ldconfig -p | awk '/libmpv\.so\.2 .*x86-64/ {print $NF}' | head -n1 || true)
[ -n "$libmpv" ] || { echo "libmpv.so.2 not found" >&2; exit 1; }
# The tray icon's plugin links it, and the app doesn't start without it; not every distro has it installed.
indicator=$(ldconfig -p | awk '/libayatana-appindicator3\.so\.1 .*x86-64/ {print $NF}' | head -n1 || true)
[ -n "$indicator" ] || { echo "libayatana-appindicator3.so.1 not found" >&2; exit 1; }

rm -rf "$appdir"
mkdir -p "$appdir/usr/lib" "$appdir/usr/share/riflay"
cp -r "$bundle"/. "$appdir/usr/share/riflay/"
# libmpv, the AppIndicator library and their dependencies into usr/lib, and what the bundle's own plugin libraries
# need too (libwebrtc's libpulse-simple)
# (linuxdeploy leaves out what every system has: glibc, GL, X11/Wayland, ALSA...).
plugins=()
for f in "$bundle"/lib/*.so; do plugins+=(--library "$f"); done
"$tools/linuxdeploy" --appdir "$appdir" --library "$libmpv" --library "$indicator" "${plugins[@]}"
# The plugin libraries themselves already sit in usr/share/riflay/lib; only what they need stays here.
for f in "$bundle"/lib/*.so; do rm -f "$appdir/usr/lib/$(basename "$f")"; done
# GTK's own stack must come from the system too: an older bundled GLib or
# libstdc++ in LD_LIBRARY_PATH would break the system's GTK on newer distros.
(cd "$appdir/usr/lib" && rm -f libglib-2.0.so* libgio-2.0.so* libgobject-2.0.so* libgmodule-2.0.so* \
  libgthread-2.0.so* libffi.so* libcairo*.so* libpango*.so* libharfbuzz*.so* libfontconfig.so* \
  libfreetype.so* libpixman-1.so* libgdk_pixbuf-2.0.so* libglycin*.so* libdbus-1.so* libsystemd.so* \
  libblkid.so* libmount.so* libselinux.so* libpcre2-*.so* libz.so* libstdc++.so* libgcc_s.so* \
  libpng16.so* libexpat.so* libuuid.so* libbsd.so* libmd.so* libdatrie.so* libthai.so* libgraphite2.so*)

# libmpv links libpipewire and libjack (and FFmpeg libusb), which the AppImage tools leave out on purpose: each has to be the system's, to
# talk to the system's sound server. A system without them (the AppImage catalog tests on one) couldn't start the app
# at all, so AppRun falls back to these copies there, and mpv then plays through PulseAudio or ALSA.
for lib in libpipewire-0.3.so.0 libjack.so.0 libusb-1.0.so.0; do
  path=$(ldconfig -p | awk -v l="$lib" '$1 == l && /x86-64/ {print $NF}' | head -n1 || true)
  [ -n "$path" ] || { echo "$lib not found" >&2; exit 1; }
  mkdir -p "$appdir/usr/lib/fallback/$lib"
  cp -L "$path" "$appdir/usr/lib/fallback/$lib/"
done

# media_kit tries "libmpv.so" first; make that the bundled one too, or a
# system libmpv would load against the bundled FFmpeg.
ln -sf libmpv.so.2 "$appdir/usr/lib/libmpv.so"

cp linux/packaging/riflay.desktop "$appdir/riflay.desktop"
cp linux/runner/riflay.png "$appdir/riflay.png"
ln -sf riflay.png "$appdir/.DirIcon"
cat > "$appdir/AppRun" <<'APPRUN'
#!/bin/sh
here="$(dirname "$(readlink -f "$0")")"
# media_kit dlopen()s libmpv by name; let it find the bundled one.
export LD_LIBRARY_PATH="$here/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
# The sound server libraries, one by one, only where the system has none of its own (see build_appimage.sh).
for dir in "$here"/usr/lib/fallback/*; do
  { ldconfig -p || /sbin/ldconfig -p; } 2>/dev/null | grep -qF "${dir##*/} " || LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$dir"
done
exec "$here/usr/share/riflay/riflay" "$@"
APPRUN
chmod +x "$appdir/AppRun"

# Update information, for AppImageUpdate and the like: the .zsync appimagetool writes next to the AppImage goes on
# the latest release with it. Not for Nightly builds, which would then update to the stable release.
update=()
[ "${RIFLAY_NIGHTLY:-}" = true ] || update=(-u "gh-releases-zsync|Araryarch67|Riflay|latest|Riflay-x86_64.AppImage.zsync")
# zstd at a high level with 1 MiB blocks: a noticeably smaller download, unpacked as fast as the default.
ARCH=x86_64 "$tools/appimagetool" "${update[@]}" --runtime-file "$tools/runtime-x86_64" --no-appstream --comp zstd   --mksquashfs-opt -Xcompression-level --mksquashfs-opt 19 --mksquashfs-opt -b --mksquashfs-opt 1M   "$appdir" "$out"
# appimagetool writes the .zsync into the current folder; it goes next to the AppImage, to be uploaded with it.
zsync=$(realpath -m "$(basename "$out").zsync")
[ ${#update[@]} -eq 0 ] || [ "$zsync" = "$out.zsync" ] || mv "$zsync" "$out.zsync"
