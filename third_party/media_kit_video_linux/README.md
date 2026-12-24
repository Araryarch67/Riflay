# Linux video renderer

Two native sources from `media_kit_video` 2.0.1 (MIT; see LICENSE). `linux/CMakeLists.txt` puts them in place of the
plugin's own; Dart and the other platforms keep the upstream package.

Riflay changes:

- Video stays on the graphics card with Flutter 3.50 and later. That embedder leaves no EGL context current where the
  plugin looks for one, so every video fell back to software: the display is now asked for directly.
- Texture names of closed videos are deleted on the drawing thread when no context is current where the video closes.

With a context current (Flutter 3.47) both files behave as upstream. Keep them in step when upgrading media_kit_video.
