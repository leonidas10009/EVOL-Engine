// Shader GLSL de Niebla Volumétrica Reactiva con Radio de Visión de Linterna (EVOL Engine).
// Características:
//   * FBM multi-octava con Domain Warping anclado al mundo (no se desliza con la cámara).
//   * Radio de visión claro alrededor del jugador (la Linterna Mágica disipa la niebla al andar).
//   * Light Scattering + bolsillos de visibilidad en torno a hogueras, cristales y luces cercanas.

extern vec2  u_camPos;
extern vec2  u_viewSize;
extern float u_zoom;
extern float u_time;
extern vec2  u_wind;
extern float u_density;
extern vec3  u_fogColor;
extern vec2  u_actorPos;
extern float u_actorRadius;
extern number u_lightCount;
extern vec4  u_lightPos[8]; // xy = world pos, z = radius, w = intensity
extern vec3  u_lightCol[8];

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0));
  float c = hash21(i + vec2(0.0, 1.0));
  float d = hash21(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  v += 0.54 * vnoise(p);
  v += 0.28 * vnoise(p * 2.07 + vec2(19.3, 7.1));
  v += 0.18 * vnoise(p * 4.19 + vec2(3.7, 28.4));
  return v;
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  if (u_density <= 0.001) return vec4(0.0);

  vec2 worldPos = u_camPos + (uv - 0.5) * (u_viewSize / max(0.05, u_zoom));
  vec2 p = worldPos * 0.0030;

  // Domain Warping en espacio de mundo con deriva suave del viento
  vec2 drift1 = u_wind * u_time * 0.00048;
  vec2 drift2 = u_wind * u_time * 0.00082 + vec2(0.009, -0.006) * u_time;
  vec2 warp = vec2(fbm(p + drift1), fbm(p + drift1 + vec2(5.2, 1.3))) - 0.5;
  float n1 = fbm(p + drift1 + warp * 1.10);
  float n2 = fbm(p * 1.80 - drift2 + warp * 0.70);
  float mist = smoothstep(0.16, 0.82, n1 * 0.62 + n2 * 0.38);

  // Radio de visión 100% nítido alrededor de Lumen (0 niebla en el interior, pared orgánica fuera)
  float edgeNoise = (n1 - 0.5) * (u_actorRadius * 0.24);
  float dActor = length(worldPos - u_actorPos) + edgeNoise;
  float visionMask = smoothstep(u_actorRadius * 0.74, u_actorRadius * 1.26, dActor);
  if (visionMask <= 0.001) return vec4(0.0);

  // Halo cálido muy sutil SOLO en el borde exterior donde la linterna toca la niebla
  float rimBand = smoothstep(u_actorRadius * 0.76, u_actorRadius * 1.02, dActor)
                * (1.0 - smoothstep(u_actorRadius * 1.02, u_actorRadius * 1.38, dActor));

  // Dispersión de luz y pequeños claros alrededor de hogueras/cristales cercanos
  vec3 scatter = vec3(0.95, 0.72, 0.34) * rimBand * 0.16;
  float lightClear = 1.0;
  int count = int(u_lightCount + 0.5);
  for (int i = 0; i < 8; i++) {
    if (i >= count) break;
    vec4 lp = u_lightPos[i];
    float d = length(worldPos - lp.xy);
    float att = clamp(1.0 - d / max(1.0, lp.z * 1.05), 0.0, 1.0);
    att = att * att;
    scatter += u_lightCol[i] * att * lp.w * 0.35;
    lightClear *= mix(1.0, 0.32, att * clamp(lp.w, 0.0, 1.0));
  }

  float fogFactor = visionMask * lightClear * mix(0.76, 1.0, mist);
  vec3 finalCol = u_fogColor + scatter * visionMask;
  float alpha = clamp(fogFactor * u_density, 0.0, 0.86);
  return vec4(finalCol, alpha) * color;
}
