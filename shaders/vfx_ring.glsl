// Shader GLSL de anillo energético estilo Effekseer (EVOL Engine).
// Genera un anillo radial con ruido angular en movimiento, grosor suave
// y decaimiento progresivo controlado por u_time y u_progress (0..1).

extern float u_time;
extern float u_progress; // 0 = inicio, 1 = fin
extern float u_thickness; // grosor normalizado del anillo (ej. 0.18)

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
    mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
    u.y
  );
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  vec2 p = (uv - 0.5) * 2.0;
  float r = length(p);
  if (r > 1.0) return vec4(0.0);

  float ang = atan(p.y, p.x);
  float n = noise(vec2(ang * 3.0 + u_time * 2.5, r * 6.0 - u_time * 3.5));
  float targetR = mix(0.18, 0.92, u_progress);
  float dist = abs(r - targetR);
  float thick = max(0.03, u_thickness * (1.0 - u_progress * 0.45));
  float band = smoothstep(thick, 0.0, dist);
  float wisps = smoothstep(0.25, 0.95, band * (0.65 + 0.55 * n));

  float fade = sin(clamp(u_progress, 0.0, 1.0) * 3.14159265);
  float alpha = wisps * (0.25 + 0.75 * fade) * (1.0 - u_progress * 0.75);
  vec3 core = mix(color.rgb, vec3(1.0), band * 0.55);
  return vec4(core, alpha * color.a);
}
