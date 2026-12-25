#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// Slow liquid in four colours (LiquidBackground): waves that bend the space the next ones are drawn in.
uniform vec2 uSize;
uniform float uTime;
uniform vec3 uDeep;
uniform vec3 uBase;
uniform vec3 uAccent;
uniform vec3 uLight;

out vec4 fragColor;

void main() {
  vec2 p = (FlutterFragCoord().xy * 2.0 - uSize) / min(uSize.x, uSize.y) * 1.15;
  float t = uTime;
  vec2 q = p;
  for (float i = 1.0; i < 5.0; i += 1.0) {
    q.x += 0.62 / i * sin(i * 1.55 * q.y + t * 0.31 + i * 1.7);
    q.y += 0.62 / i * cos(i * 1.35 * q.x - t * 0.27 + i * 2.3);
  }
  float a = 0.5 + 0.5 * sin(q.x * 1.25 + t * 0.11);
  float b = 0.5 + 0.5 * cos(q.y * 1.45 - q.x * 0.55 + t * 0.09);
  vec3 c = mix(uDeep, uBase, smoothstep(0.05, 0.85, a));
  c = mix(c, uAccent, smoothstep(0.42, 1.0, b) * 0.9);
  // Where two currents fold, the surface catches a little light.
  float fold = 1.0 - abs(sin(q.x * 1.25 + q.y * 1.1));
  c = mix(c, uLight, pow(fold, 4.5) * 0.42 * a);
  c = mix(c, uDeep, 0.3 * smoothstep(0.6, 0.0, a * 0.6 + b * 0.6));
  // Under a step of colour of noise, so the slow blends have no bands.
  float n = fract(52.9829189 * fract(dot(FlutterFragCoord().xy, vec2(0.06711056, 0.00583715)) + t * 3.1));
  fragColor = vec4(c + (n - 0.5) / 160.0, 1.0);
}
