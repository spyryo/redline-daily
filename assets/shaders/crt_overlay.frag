#version 460 core
#include <flutter/runtime_effect.glsl>

// One-pass CRT overlay: scanlines, film grain, sweep band, vignette, flicker.
// Drawn on top of the app as a translucent layer (premultiplied output).

uniform vec2 uSize;
uniform float uTime;      // seconds
uniform float uScan;      // scanline darkness 0..1
uniform float uGrain;     // grain opacity 0..1
uniform float uSweep;     // sweep band brightness 0..1
uniform float uVignette;  // vignette darkness 0..1
uniform float uFlicker;   // flicker amplitude 0..1
uniform vec4 uDark;       // colour used for darkening (rgb, unused a)
uniform vec4 uLight;      // colour used for brightening (rgb, unused a)

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(443.897, 441.423));
  p += dot(p, p.yx + 19.19);
  return fract((p.x + p.y) * p.x);
}

void main() {
  vec2 fc = FlutterFragCoord().xy;
  vec2 uv = fc / uSize;

  // Darkening terms.
  float scan = (mod(fc.y, 3.0) < 1.0) ? uScan : 0.0;
  vec2 d = (uv - 0.5) * vec2(uSize.x / uSize.y, 1.0);
  float vig = smoothstep(0.55, 1.15, length(d) * 1.2) * uVignette;
  float flick = uFlicker * (0.5 + 0.5 * sin(uTime * 61.0) * sin(uTime * 7.3));
  float g = hash(floor(fc / 1.5) + floor(uTime * 24.0)) - 0.5;
  float darkA = clamp(scan + vig + flick + max(-g, 0.0) * uGrain * 2.0, 0.0, 0.95);

  // Brightening terms: sweep band travelling down (8 s cycle) + grain.
  float pos = fract(uTime / 8.0) * 1.3 - 0.15;
  float band = exp(-pow((uv.y - pos) * 14.0, 2.0)) * uSweep;
  float lightA = clamp(band + max(g, 0.0) * uGrain * 2.0, 0.0, 0.5);

  // light OVER dark, premultiplied.
  vec3 rgb = uLight.rgb * lightA + uDark.rgb * darkA * (1.0 - lightA);
  float a = lightA + darkA * (1.0 - lightA);
  fragColor = vec4(rgb, a);
}
