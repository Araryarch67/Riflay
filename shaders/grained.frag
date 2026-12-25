#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// A small picture stretched over the view with the film grain on it, in one go (LiquidBackground): the grain laid over
// it afterwards filled the whole window a second time in every frame.
uniform vec2 uSize;
// Side of a grain tile here, and how strong the grain is.
uniform float uSide;
uniform float uStrength;
uniform vec3 uTint;
uniform sampler2D uPicture;
uniform sampler2D uGrain;

out vec4 fragColor;

void main() {
  vec2 at = FlutterFragCoord().xy;
  vec3 color = texture(uPicture, at / uSize).rgb;
  vec4 grain = texture(uGrain, fract(at / uSide)) * uStrength;
  fragColor = vec4(color * (1.0 - grain.a) + grain.rgb * uTint, 1.0);
}
