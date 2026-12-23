// Shader GLSL de vórtice mágico animado para el Portal Rúnico (EVOL Engine).
// Combina distorsión en coordenadas polares (brazos en espiral), ruido orgánico
// y núcleo abisal pulsante controlado por u_time y u_power (0..1).

extern float u_time;
extern float u_power; // 0.45 en reposo, 1.0 cuando el portal está completamente abierto

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
    mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
    u.y
  );
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  vec2 p = (uv - 0.5) * 2.0;
  float r = length(p);
  if (r > 1.0) return vec4(0.0);

  float speed = mix(1.4, 3.2, u_power);
  float angle = atan(p.y, p.x);
  // Torsión espiral más intensa hacia el centro del vórtice
  float twist = angle + (1.0 - r) * (4.8 + u_power * 2.4) - u_time * speed;

  float arms = sin(twist * 3.0) * 0.5 + 0.5;
  float n1 = noise(vec2(twist * 1.6, r * 5.0 - u_time * (1.2 + u_power)));
  float n2 = noise(vec2(p.x * 4.0 + u_time * 0.6, p.y * 4.0 - u_time * 0.8));
  float swirl = smoothstep(0.18, 0.92, arms * 0.65 + n1 * 0.45 + n2 * 0.20);

  // Máscara ovalada suave en el borde y núcleo abisal oscuro en el centro
  float edgeFade = smoothstep(1.0, 0.48, r);
  float rimGlow = smoothstep(0.55, 0.88, r) * smoothstep(1.0, 0.82, r);
  float coreVoid = smoothstep(0.06, 0.34, r);

  vec3 deepCol = vec3(0.04, 0.16, 0.38);
  vec3 cyanCol = vec3(0.18, 0.88, 1.0);
  vec3 violetCol = vec3(0.52, 0.32, 1.0);

  vec3 col = mix(deepCol, cyanCol, swirl * coreVoid);
  col = mix(col, violetCol, rimGlow * (0.45 + 0.35 * sin(u_time * 3.0 + angle * 2.0)));
  col += cyanCol * rimGlow * (0.65 + 0.55 * u_power);

  float pulse = 0.85 + 0.15 * sin(u_time * 4.2);
  float alpha = edgeFade * (0.55 + 0.45 * swirl) * (0.55 + 0.45 * u_power) * pulse;
  return vec4(col * (0.75 + 0.55 * u_power), alpha) * color;
}
