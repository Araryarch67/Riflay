#version 460 core
#include <flutter/runtime_effect.glsl>

// The song's cover as if painted on water: slow swells and ripples bend it, and light runs along their slopes.
precision highp float;

uniform vec2 uSize;
uniform vec2 uCoverSize;
uniform float uTime;
uniform sampler2D uCover;

out vec4 fragColor;

vec2 swell(vec2 p, float t) {
  vec2 q = p;
  for (float i = 1.0; i < 4.0; i += 1.0) {
    q += vec2(sin(q.y * 2.3 * i + t * 0.42 + i * 1.7), cos(q.x * 2.1 * i - t * 0.36 + i * 2.6)) * 0.13 / i;
  }
  return q - p;
}

vec3 cover(vec2 uv) {
  // Mirrored past its edges, so none of them show.
  vec2 m = abs(mod(uv + 1.0, 2.0) - 1.0);
#ifdef IMPELLER_TARGET_OPENGLES
  m.y = 1.0 - m.y;
#endif
  return texture(uCover, clamp(m, 0.002, 0.998)).rgb;
}

void main() {
  vec2 at = FlutterFragCoord().xy;
  // Fills the space without stretching the cover.
  float fit = max(uSize.x / uCoverSize.x, uSize.y / uCoverSize.y) * 1.18; // room for the bending
  vec2 uv = (at - uSize * 0.5) / (uCoverSize * fit) + 0.5;
  vec2 p = (at - uSize * 0.5) / max(uSize.x, uSize.y) * 2.2;

  vec2 bend = swell(p, uTime);
  float e = 0.02;
  float slope = (swell(p + vec2(e, e), uTime).x - bend.x + swell(p + vec2(e, -e), uTime).y - bend.y) / e;

  vec2 to = uv + bend * 0.28;
  vec3 c = cover(to);
  c += c * smoothstep(0.35, 1.3, slope) * 0.35;
  c *= 1.0 - smoothstep(0.35, 1.3, -slope) * 0.25;
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
