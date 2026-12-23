// Shader GLSL AAA de Terrain Splatting Orgánico de 6 Capas (EVOL Engine).
// Dual-Splatmap (splatmap RGBA = capas 1..4, u_splat2 RG = capas 5..6) + Mega-Tiles 2x2:
//   1. Domain Warping multi-octava (FBM) sobre las UV de ambos splatmaps.
//   2. Anti-Repetición Estocástica (Inigo Quilez 2-Fetch) en capas orgánicas.
//   3. Height-Based Softmax Blending exponencial sobre las 6 capas simultáneamente.
//   4. Seam AO (oclusión de junta húmeda) + Color Bleed de musgo y tierra.

extern Image u_tex0;          // Capa 1 (R): Losa de piedra variada (2x2)
extern Image u_tex1;          // Capa 2 (G): Césped y musgo de bosque (2x2)
extern Image u_tex2;          // Capa 3 (B): Sendero de adoquín (2x2)
extern Image u_tex3;          // Capa 4 (A): Tierra batida y guijarros (2x2)
extern Image u_tex4;          // Capa 5 (S2.R): Ruinas agrietadas / medallones (2x2)
extern Image u_tex5;          // Capa 6 (S2.G): Piedra rúnica / escarcha arcana (2x2)
extern Image u_splat2;        // Segundo splatmap (R = capa 5, G = capa 6)
extern vec2  u_tileScale;     // Repeticiones por unidad UV del splatmap
extern float u_depth;         // Suavidad del Height-Based Softmax
extern float u_macroStrength; // Variación orgánica a gran escala
extern float u_wetness;       // Humedad dinámica por lluvia/charcos (0..1)
extern float u_time;          // Tiempo global para flujo animado de agua/lava/veneno
extern float u_layerType0;    // 0=static, 1=water, 2=lava, 3=poison, 4=arcane
extern float u_layerType1;
extern float u_layerType2;
extern float u_layerType3;
extern float u_layerType4;
extern float u_layerType5;

float heightOf(vec3 rgb) {
  return dot(rgb, vec3(0.299, 0.587, 0.114));
}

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
  v += 0.58 * vnoise(p);
  v += 0.28 * vnoise(p * 2.13 + vec2(17.1, 31.7));
  v += 0.14 * vnoise(p * 4.37 + vec2(43.2, 11.4));
  return v;
}

vec2 warpSplatUV(vec2 uv) {
  vec2 q = vec2(fbm(uv * 18.0), fbm(uv * 18.0 + vec2(5.2, 1.3))) - 0.5;
  vec2 r = vec2(vnoise(uv * 46.0 + q * 2.2), vnoise(uv * 46.0 + vec2(8.3, 2.8) + q * 2.2)) - 0.5;
  return clamp(uv + q * 0.026 + r * 0.009, 0.002, 0.998);
}

// Filtro Gaussiano 2D de 13 muestras (2 anillos) sobre el splatmap deformado para eliminar cortes abruptos
vec4 sampleGaussian13(Image img, vec2 wuv) {
  vec2 d1 = vec2(0.0085, 0.0110);
  vec2 d2 = vec2(0.0175, 0.0225);
  vec4 w = Texel(img, wuv) * 0.22;
  // Anillo interior (cardinales + diagonales)
  w += Texel(img, clamp(wuv + vec2( d1.x,  0.0 ), 0.0, 1.0)) * 0.10;
  w += Texel(img, clamp(wuv + vec2(-d1.x,  0.0 ), 0.0, 1.0)) * 0.10;
  w += Texel(img, clamp(wuv + vec2( 0.0 ,  d1.y), 0.0, 1.0)) * 0.10;
  w += Texel(img, clamp(wuv + vec2( 0.0 , -d1.y), 0.0, 1.0)) * 0.10;
  w += Texel(img, clamp(wuv + vec2( d1.x,  d1.y), 0.0, 1.0)) * 0.055;
  w += Texel(img, clamp(wuv + vec2(-d1.x,  d1.y), 0.0, 1.0)) * 0.055;
  w += Texel(img, clamp(wuv + vec2( d1.x, -d1.y), 0.0, 1.0)) * 0.055;
  w += Texel(img, clamp(wuv + vec2(-d1.x, -d1.y), 0.0, 1.0)) * 0.055;
  // Anillo exterior Gaussiano (difuminado ancho en uniones entre materiales)
  w += Texel(img, clamp(wuv + vec2( d2.x,  0.0 ), 0.0, 1.0)) * 0.04;
  w += Texel(img, clamp(wuv + vec2(-d2.x,  0.0 ), 0.0, 1.0)) * 0.04;
  w += Texel(img, clamp(wuv + vec2( 0.0 ,  d2.y), 0.0, 1.0)) * 0.04;
  w += Texel(img, clamp(wuv + vec2( 0.0 , -d2.y), 0.0, 1.0)) * 0.04;
  return w;
}

vec3 sampleNoTile(Image tex, vec2 tuv, float freq) {
  float k = vnoise(tuv * freq);
  float l = k * 7.0;
  float f = fract(l);
  float ia = floor(l);
  float ib = ia + 1.0;
  vec2 offa = sin(vec2(3.17, 7.23) * ia) * 0.65;
  vec2 offb = sin(vec2(3.17, 7.23) * ib) * 0.65;
  vec3 ca = Texel(tex, tuv + offa).rgb;
  vec3 cb = Texel(tex, tuv + offb).rgb;
  vec3 diff = ca - cb;
  float varPres = (diff.r + diff.g + diff.b) * 0.12;
  return mix(ca, cb, smoothstep(0.18, 0.82, f - varPres));
}

// Muestreo Dual-Phase Flow para capas animadas (agua, lava, veneno) sin saltos ni costuras
vec3 sampleLayer(Image tex, vec2 tuv, float freq, float ltype, bool noTile) {
  if (ltype >= 0.5 && ltype < 3.5) {
    float speed = ltype < 1.5 ? 0.42 : (ltype < 2.5 ? 0.20 : 0.28);
    vec2 dir = ltype < 1.5 ? vec2(0.45, 0.28) : (ltype < 2.5 ? vec2(0.30, 0.18) : vec2(-0.18, 0.24));
    float t = u_time * speed;
    float p0 = fract(t);
    float p1 = fract(t + 0.5);
    float blend = abs(p0 - 0.5) * 2.0;
    vec2 flow = dir + (vec2(vnoise(tuv * 1.5), vnoise(tuv * 1.5 + 5.1)) - 0.5) * 0.45;
    vec3 a = Texel(tex, tuv - flow * p0 * 0.35).rgb;
    vec3 b = Texel(tex, tuv - flow * p1 * 0.35).rgb;
    return mix(a, b, blend);
  }
  return noTile ? sampleNoTile(tex, tuv, freq) : Texel(tex, tuv).rgb;
}

vec4 effect(vec4 color, Image splatmap, vec2 uv, vec2 sc) {
  vec2 wuv = warpSplatUV(uv);
  vec4 w1 = sampleGaussian13(splatmap, wuv);
  vec4 w2 = sampleGaussian13(u_splat2, wuv);
  vec2 tuv = uv * u_tileScale;

  // Muestreo de las 6 capas (soporta flujo animado Dual-Phase en agua, lava y veneno)
  vec3 c0 = sampleLayer(u_tex0, tuv, 0.30, u_layerType0, false);
  vec3 c1 = sampleLayer(u_tex1, tuv * 1.15, 0.36, u_layerType1, true);
  vec3 c2 = sampleLayer(u_tex2, tuv * 1.08, 0.32, u_layerType2, true);
  vec3 c3 = sampleLayer(u_tex3, tuv * 1.12, 0.34, u_layerType3, true);
  vec3 c4 = sampleLayer(u_tex4, tuv, 0.30, u_layerType4, false);
  vec3 c5 = sampleLayer(u_tex5, tuv, 0.28, u_layerType5, true);

  float nOrg = (fbm(tuv * 2.4) - 0.5) * 0.30;
  float stoneCrevice = smoothstep(0.36, 0.08, heightOf(c0));

  // Fusión híbrida Gaussiana + Height-Based Softmax suave (cero cortes bruscos)
  float s0 = (heightOf(c0) * 0.65 + nOrg * 0.30) * 0.65 + w1.r * 1.45;
  float s1 = (heightOf(c1) * 0.55 + nOrg + stoneCrevice * 0.25) * 0.65 + w1.g * 1.45;
  float s2 = (heightOf(c2) * 0.62 + nOrg * 0.65 + stoneCrevice * 0.12) * 0.65 + w1.b * 1.45;
  float s3 = (heightOf(c3) * 0.58 + nOrg * 0.80 + stoneCrevice * 0.20) * 0.65 + w1.a * 1.45;
  float s4 = (heightOf(c4) * 0.66 + nOrg * 0.40) * 0.65 + w2.r * 1.45;
  float s5 = (heightOf(c5) * 0.64 + nOrg * 0.40) * 0.65 + w2.g * 1.45;

  float contrast = clamp(0.62 / max(0.10, u_depth), 1.8, 3.8);
  float m = max(max(max(s0, s1), max(s2, s3)), max(s4, s5));
  float h0 = max(w1.r, 0.0) * exp(contrast * (s0 - m));
  float h1 = max(w1.g, 0.0) * exp(contrast * (s1 - m));
  float h2 = max(w1.b, 0.0) * exp(contrast * (s2 - m));
  float h3 = max(w1.a, 0.0) * exp(contrast * (s3 - m));
  float h4 = max(w2.r, 0.0) * exp(contrast * (s4 - m));
  float h5 = max(w2.g, 0.0) * exp(contrast * (s5 - m));
  float hSum = max(h0 + h1 + h2 + h3 + h4 + h5, 0.0001);

  float gSum = max(w1.r + w1.g + w1.b + w1.a + w2.r + w2.g, 0.0001);
  // Mezcla 50/50 entre degradado Gaussiano puro y Height-Softmax para uniones sedosas y naturales
  float b0 = mix(w1.r / gSum, h0 / hSum, 0.52);
  float b1 = mix(w1.g / gSum, h1 / hSum, 0.52);
  float b2 = mix(w1.b / gSum, h2 / hSum, 0.52);
  float b3 = mix(w1.a / gSum, h3 / hSum, 0.52);
  float b4 = mix(w2.r / gSum, h4 / hSum, 0.52);
  float b5 = mix(w2.g / gSum, h5 / hSum, 0.52);

  vec3 finalRgb = c0 * b0 + c1 * b1 + c2 * b2 + c3 * b3 + c4 * b4 + c5 * b5;

  // Seam AO (micro-sombra húmeda en las fronteras) + Color Bleed de musgo y tierra
  float dominant = max(max(max(b0, b1), max(b2, b3)), max(b4, b5));
  float seam = clamp((1.0 - dominant) * 1.65, 0.0, 1.0);
  finalRgb *= (1.0 - seam * 0.20);

  float mossAura = smoothstep(0.03, 0.55, w1.g) * (1.0 - b1) * (0.35 + 0.65 * stoneCrevice);
  finalRgb = mix(finalRgb, finalRgb * vec3(0.74, 0.98, 0.72), mossAura * 0.58);

  float dirtAura = smoothstep(0.04, 0.55, w1.a) * (1.0 - b3) * (0.30 + 0.70 * stoneCrevice);
  finalRgb = mix(finalRgb, finalRgb * vec3(0.95, 0.84, 0.72), dirtAura * 0.45);

  if (u_macroStrength > 0.001) {
    float macro = (fbm(uv * 10.5) - 0.5) * 2.0;
    finalRgb *= (1.0 + macro * u_macroStrength);
  }

  // 5. Agua estilizada (estilo Romestead): espuma animada en orillas, gradiente de profundidad,
  // reflejo difuso de nubes y destellos superficiales sobre cualquier capa marcada como "water" (ltype == 1)
  float waterW = 0.0;
  if (u_layerType0 >= 0.5 && u_layerType0 < 1.5) waterW += b0;
  if (u_layerType1 >= 0.5 && u_layerType1 < 1.5) waterW += b1;
  if (u_layerType2 >= 0.5 && u_layerType2 < 1.5) waterW += b2;
  if (u_layerType3 >= 0.5 && u_layerType3 < 1.5) waterW += b3;
  if (u_layerType4 >= 0.5 && u_layerType4 < 1.5) waterW += b4;
  if (u_layerType5 >= 0.5 && u_layerType5 < 1.5) waterW += b5;

  if (waterW > 0.04) {
    float depthFactor = smoothstep(0.28, 0.88, waterW);
    // Gradiente de profundidad: orilla turquesa clara -> centro azul profundo
    vec3 depthTint = mix(vec3(1.06, 1.10, 1.12), vec3(0.58, 0.72, 0.88), depthFactor);
    finalRgb = mix(finalRgb, finalRgb * depthTint, smoothstep(0.08, 0.45, waterW));

    // Espuma animada orgánica abrazando la línea de orilla (Shoreline Foam)
    float foamNoise = fbm(tuv * 4.2 + vec2(u_time * 0.42, -u_time * 0.28));
    float shoreBand = smoothstep(0.14, 0.40, waterW) * smoothstep(0.76, 0.44, waterW);
    float foamMask = smoothstep(0.36, 0.72, foamNoise + shoreBand * 0.55) * shoreBand;
    finalRgb = mix(finalRgb, vec3(0.86, 0.94, 0.98), foamMask * 0.72);

    // Reflejo difuso de nubes/cielo + destellos blancos dispersos (glints) en agua abierta
    float cloudSheen = fbm(tuv * 0.75 + vec2(u_time * 0.06, u_time * 0.04));
    finalRgb += vec3(0.08, 0.13, 0.17) * smoothstep(0.45, 0.82, cloudSheen) * depthFactor;
    float glintNoise = vnoise(tuv * 7.5 + vec2(u_time * 0.85, -u_time * 0.52));
    float glint = smoothstep(0.88, 0.97, glintNoise) * depthFactor;
    finalRgb += vec3(0.72, 0.88, 0.98) * glint * 0.55;
  }

  // 6. Humedad orgánica por lluvia: oscurece poros/grietas y aporta brillo húmedo sutil (sin cuadrícula)
  if (u_wetness > 0.005) {
    float puddleNoise = smoothstep(0.42, 0.78, fbm(uv * 13.0));
    float wetMask = clamp(u_wetness * (0.35 + 0.65 * puddleNoise + 0.30 * stoneCrevice), 0.0, 1.0);
    finalRgb *= mix(1.0, 0.76, wetMask);
    // Reflejo azulado sutil en las zonas más húmedas
    finalRgb += vec3(0.03, 0.05, 0.08) * puddleNoise * u_wetness * 0.45;
  }

  return vec4(finalRgb, 1.0) * color;
}
