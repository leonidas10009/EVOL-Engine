// Shader GLSL AAA de Emisión HDR para Terrenos Animados (EVOL Engine).
// Dibuja la emisión de capas luminosas (lava, ácido/veneno, esporas, cristal arcano)
// directamente en el G-Buffer de emisión para alimentar Bloom HDR y Radiance Cascades GI.

extern Image u_tex0;
extern Image u_tex1;
extern Image u_tex2;
extern Image u_tex3;
extern Image u_tex4;
extern Image u_tex5;
extern Image u_splat2;
extern vec2  u_tileScale;
extern float u_time;
extern float u_layerType0; // 0=static, 1=water, 2=lava, 3=poison, 4=arcane
extern float u_layerType1;
extern float u_layerType2;
extern float u_layerType3;
extern float u_layerType4;
extern float u_layerType5;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
    mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
    f.y
  );
}

vec3 sampleFlowDual(Image tex, vec2 tuv, float speed, vec2 dir) {
  float t = u_time * speed;
  float p0 = fract(t);
  float p1 = fract(t + 0.5);
  float blend = abs(p0 - 0.5) * 2.0;
  vec2 flow = dir + (vec2(vnoise(tuv * 1.4), vnoise(tuv * 1.4 + 4.7)) - 0.5) * 0.45;
  vec3 c0 = Texel(tex, tuv - flow * p0 * 0.35).rgb;
  vec3 c1 = Texel(tex, tuv - flow * p1 * 0.35).rgb;
  return mix(c0, c1, blend);
}

vec3 layerEmission(Image tex, vec2 tuv, float ltype, float weight) {
  if (weight <= 0.01 || ltype < 1.5) return vec3(0.0);
  if (ltype < 2.5) {
    // Lava (2): grietas incandescentes pulsantes
    vec3 c = sampleFlowDual(tex, tuv, 0.22, vec2(0.35, 0.20));
    float hot = smoothstep(0.45, 0.85, c.r - c.b * 0.5);
    float pulse = 0.78 + 0.32 * sin(u_time * 2.8 + vnoise(tuv * 2.0) * 6.28);
    return vec3(1.0, 0.38, 0.08) * hot * pulse * weight * 1.35;
  } else if (ltype < 3.5) {
    // Veneno / Ácido (3): brillo verde tóxico burbujeante
    vec3 c = sampleFlowDual(tex, tuv, 0.28, vec2(-0.18, 0.25));
    float toxic = smoothstep(0.38, 0.78, c.g - c.r * 0.35);
    float pulse = 0.72 + 0.35 * sin(u_time * 3.4 + vnoise(tuv * 3.1) * 6.28);
    return vec3(0.30, 0.95, 0.22) * toxic * pulse * weight * 0.95;
  } else {
    // Arcano / Esporas / Cristal (4): brillo cian/violeta sutil
    vec3 c = Texel(tex, tuv).rgb;
    float glow = smoothstep(0.48, 0.85, max(c.b, c.g) - c.r * 0.25);
    float pulse = 0.75 + 0.28 * sin(u_time * 2.1 + vnoise(tuv * 1.8) * 6.28);
    return c * glow * pulse * weight * 0.85;
  }
}

vec4 effect(vec4 color, Image splatmap, vec2 uv, vec2 sc) {
  vec4 w1 = Texel(splatmap, uv);
  vec4 w2 = Texel(u_splat2, uv);
  vec2 tuv = uv * u_tileScale;

  vec3 em = vec3(0.0);
  em += layerEmission(u_tex0, tuv, u_layerType0, w1.r);
  em += layerEmission(u_tex1, tuv, u_layerType1, w1.g);
  em += layerEmission(u_tex2, tuv, u_layerType2, w1.b);
  em += layerEmission(u_tex3, tuv, u_layerType3, w1.a);
  em += layerEmission(u_tex4, tuv, u_layerType4, w2.r);
  em += layerEmission(u_tex5, tuv, u_layerType5, w2.g);
  return vec4(em, 1.0) * color;
}
