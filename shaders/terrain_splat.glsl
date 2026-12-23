// Shader GLSL de Terrain Splatting en tiempo real con Height-Based Blending (EVOL Engine).
// Mezcla hasta 4 texturas repetibles según los canales RGBA de un splatmap,
// usando la luminancia de cada capa como mapa de altura implícito para que el césped
// y la tierra se cuelen orgánicamente por las grietas entre las losas de piedra.

extern Image u_tex0;      // Canal R (ej. piedra tallada)
extern Image u_tex1;      // Canal G (ej. césped / bosque)
extern Image u_tex2;      // Canal B (ej. tierra / sendero)
extern Image u_tex3;      // Canal A (ej. piedra rúnica / musgo)
extern vec2  u_tileScale; // Repeticiones por unidad UV del splatmap
extern float u_depth;     // Profundidad de contraste del height-blending (ej. 0.18)

float heightOf(vec3 rgb) {
  return dot(rgb, vec3(0.299, 0.587, 0.114));
}

vec4 effect(vec4 color, Image splatmap, vec2 uv, vec2 sc) {
  vec4 w = Texel(splatmap, uv);
  vec2 tuv = uv * u_tileScale;

  vec3 c0 = Texel(u_tex0, tuv).rgb;
  vec3 c1 = Texel(u_tex1, tuv).rgb;
  vec3 c2 = Texel(u_tex2, tuv).rgb;
  vec3 c3 = Texel(u_tex3, tuv).rgb;

  // Height-based blending: la capa más alta (piedra elevada) domina sobre
  // las juntas oscuras donde se acumula la tierra o el césped.
  float h0 = heightOf(c0) * 0.65 + w.r;
  float h1 = heightOf(c1) * 0.55 + w.g;
  float h2 = heightOf(c2) * 0.55 + w.b;
  float h3 = heightOf(c3) * 0.60 + w.a;

  float ma = max(max(h0, h1), max(h2, h3)) - max(0.02, u_depth);
  float b0 = max(h0 - ma, 0.0) * step(0.001, w.r);
  float b1 = max(h1 - ma, 0.0) * step(0.001, w.g);
  float b2 = max(h2 - ma, 0.0) * step(0.001, w.b);
  float b3 = max(h3 - ma, 0.0) * step(0.001, w.a);

  float sum = max(b0 + b1 + b2 + b3, 0.0001);
  vec3 finalRgb = (c0 * b0 + c1 * b1 + c2 * b2 + c3 * b3) / sum;
  return vec4(finalRgb, 1.0) * color;
}
