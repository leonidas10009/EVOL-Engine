// Shader GLSL de Sombras de Nubes + God Rays Volumétricos Acoplados (EVOL Engine).
// En modo u_pass = 0 dibuja sombras suaves de nubes desplazándose en espacio de mundo (multiply/alpha).
// En modo u_pass = 1 dibuja haces de luz diagonales (God Rays aditivos) atenuados por las mismas nubes.

extern vec2  u_camPos;
extern vec2  u_viewSize;
extern float u_zoom;
extern float u_time;
extern vec2  u_wind;
extern float u_cloudDensity;
extern float u_rayStrength;
extern vec3  u_rayColor;
extern number u_pass; // 0 = cloud shadows, 1 = god rays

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
  v += 0.56 * vnoise(p);
  v += 0.30 * vnoise(p * 2.05 + vec2(11.4, 23.1));
  v += 0.14 * vnoise(p * 4.11 + vec2(4.2, 9.7));
  return v;
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  vec2 worldPos = u_camPos + (uv - 0.5) * (u_viewSize / max(0.05, u_zoom));
  vec2 cloudDrift = u_wind * u_time * 0.00028 + vec2(0.006, 0.002) * u_time;
  float cloud = smoothstep(0.36, 0.78, fbm(worldPos * 0.0014 + cloudDrift));

  if (u_pass < 0.5) {
    // Pasada 0: Sombras de nubes suaves en espacio de mundo
    float shadowAlpha = cloud * u_cloudDensity * 0.36;
    return vec4(0.02, 0.04, 0.09, shadowAlpha) * color;
  }

  // Pasada 1: God Rays diagonales en espacio de mundo, modulados por huecos entre nubes
  if (u_rayStrength <= 0.001) return vec4(0.0);
  vec2 dir = normalize(vec2(0.42, 0.91));
  vec2 perp = vec2(-dir.y, dir.x);
  float across = dot(worldPos, perp) * 0.0048;
  float along = dot(worldPos, dir) * 0.0012;

  float shaft1 = smoothstep(0.46, 0.86, vnoise(vec2(across * 1.4 + u_time * 0.04, along * 0.35)));
  float shaft2 = smoothstep(0.52, 0.90, vnoise(vec2(across * 2.9 - u_time * 0.03, along * 0.55 + 7.1)));
  float shafts = (shaft1 * 0.65 + shaft2 * 0.35);

  // Fade vertical suave en pantalla para que los rayos entren desde arriba y se disuelvan al bajar
  float vertFade = smoothstep(1.05, 0.10, uv.y) * smoothstep(-0.05, 0.18, uv.y);
  // Cuando una nube pasa encima, el rayo se atenúa de forma orgánica
  float skyOpen = 1.0 - cloud * 0.78;
  float intensity = shafts * vertFade * skyOpen * u_rayStrength * 0.24;
  return vec4(u_rayColor * intensity, intensity) * color;
}
