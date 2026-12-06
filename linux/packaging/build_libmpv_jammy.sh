#!/usr/bin/env bash
# Builds libmpv.so.2 into /usr/local on Ubuntu 22.04, the oldest LTS still supported, which ships only libmpv.so.1.
# The AppImage is built there so that it runs on every system with that glibc or newer (the AppImage catalog tests
# on 22.04). Same mpv as Ubuntu 24.04's (0.37), with the libplacebo it needs; FFmpeg is 22.04's own (4.4).
# Usage (as root, in an ubuntu:22.04 container): linux/packaging/build_libmpv_jammy.sh
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates git python3-pip python3-jinja2 pkg-config gcc g++ \
  libavcodec-dev libavformat-dev libavfilter-dev libavdevice-dev libswscale-dev libswresample-dev libavutil-dev \
  libass-dev libasound2-dev libpulse-dev libpipewire-0.3-dev libjack-jackd2-dev libuchardet-dev liblcms2-dev \
  libdrm-dev libegl-dev libgl-dev libgbm-dev libx11-dev libxext-dev libxrandr-dev libxinerama-dev libxss-dev \
  libxpresent-dev libxkbcommon-dev libwayland-dev wayland-protocols libva-dev libvdpau-dev zlib1g-dev
# 22.04's meson is older than these need.
pip3 install -q 'meson==1.5.2' 'ninja==1.11.1.1'

src=$(mktemp -d)
git clone -q --depth 1 --branch v6.338.2 --recurse-submodules https://code.videolan.org/videolan/libplacebo.git "$src/libplacebo"
meson setup "$src/libplacebo/build" "$src/libplacebo" --buildtype=release --prefix=/usr/local --libdir=lib \
  -Dvulkan=disabled -Dshaderc=disabled -Dglslang=disabled -Dd3d11=disabled -Ddemos=false -Dtests=false
ninja -C "$src/libplacebo/build" install

git clone -q --depth 1 --branch v0.37.0 https://github.com/mpv-player/mpv.git "$src/mpv"
PKG_CONFIG_PATH=/usr/local/lib/pkgconfig meson setup "$src/mpv/build" "$src/mpv" --buildtype=release \
  --prefix=/usr/local --libdir=lib -Dlibmpv=true -Dcplayer=false -Dlua=disabled -Djavascript=disabled -Dmanpage-build=disabled \
  -Dvulkan=disabled
ninja -C "$src/mpv/build" install
ldconfig
rm -rf "$src"
