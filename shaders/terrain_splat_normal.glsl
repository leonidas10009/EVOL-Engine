// Shader GLSL AAA de Normal Map Blending de 6 Capas para Terrain Splatting Orgánico (EVOL Engine).
// Sincronizado al píxel con terrain_splat.glsl (Dual-Splatmap + Domain Warping + Softmax).

extern Image u_tex0;
extern Image u_tex1;
extern Image u_tex2;
extern Image u_tex3;
extern Image u_tex4;
extern Image u_tex5;
extern Image u_norm0;
extern Image u_norm1;
extern Image u_norm2;
extern Image u_norm3;
extern Image u_norm4;
extern Image u_norm5;
extern Image u_splat2;
extern vec2  u_tileScale;
extern float u_depth;
extern float u_wetness;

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

vec4 sampleGaussian13(Image img, vec2 wuv) {
  vec2 d1 = vec2(0.0085, 0.0110);
  vec2 d2 = vec2(0.0175, 0.0225);
  vec4 w = Texel(img, wuv) * 0.22;
  w += Texel(img, clamp(wuv + vec2( d1.x,  0.0 ), 0.0, 1.0)) * 0.10;
  w += Texel(img, clamp(wuv + vec2(-d1.x,  0.0 ), 0.0, 1.0)) * 0.10;
  w += Texel(img, clamp(wuv + vec2( 0.0 ,  d1.y), 0.0, 1.0)) * 0.10;
  w += Texel(img, clamp(wuv + vec2( 0.0 , -d1.y), 0.0, 1.0)) * 0.10;
  w += Texel(img, clamp(wuv + vec2( d1.x,  d1.y), 0.0, 1.0)) * 0.055;
  w += Texel(img, clamp(wuv + vec2(-d1.x,  d1.y), 0.0, 1.0)) * 0.055;
  w += Texel(img, clamp(wuv + vec2( d1.x, -d1.y), 0.0, 1.0)) * 0.055;
  w += Texel(img, clamp(wuv + vec2(-d1.x, -d1.y), 0.0, 1.0)) * 0.055;
  w += Texel(img, clamp(wuv + vec2( d2.x,  0.0 ), 0.0, 1.0)) * 0.04;
  w += Texel(img, clamp(wuv + vec2(-d2.x,  0.0 ), 0.0, 1.0)) * 0.04;
  w += Texel(img, clamp(wuv + vec2( 0.0 ,  d2.y), 0.0, 1.0)) * 0.04;
  w += Texel(img, clamp(wuv + vec2( 0.0 , -d2.y), 0.0, 1.0)) * 0.04;
  return w;
}

vec3 unpackNormal(vec3 enc) {
  return normalize(enc * 2.0 - 1.0);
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

vec4 effect(vec4 color, Image splatmap, vec2 uv, vec2 sc) {
  vec2 wuv = warpSplatUV(uv);
  vec4 w1 = sampleGaussian13(splatmap, wuv);
  vec4 w2 = sampleGaussian13(u_splat2, wuv);
  vec2 tuv = uv * u_tileScale;

  vec3 c0 = Texel(u_tex0, tuv).rgb;
  vec3 c1 = sampleNoTile(u_tex1, tuv * 1.15, 0.36);
  vec3 c2 = sampleNoTile(u_tex2, tuv * 1.08, 0.32);
  vec3 c3 = sampleNoTile(u_tex3, tuv * 1.12, 0.34);
  vec3 c4 = Texel(u_tex4, tuv).rgb;
  vec3 c5 = sampleNoTile(u_tex5, tuv, 0.28);

  float nOrg = (fbm(tuv * 2.4) - 0.5) * 0.30;
  float stoneCrevice = smoothstep(0.36, 0.08, heightOf(c0));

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
  float b0 = mix(w1.r / gSum, h0 / hSum, 0.52);
  float b1 = mix(w1.g / gSum, h1 / hSum, 0.52);
  float b2 = mix(w1.b / gSum, h2 / hSum, 0.52);
  float b3 = mix(w1.a / gSum, h3 / hSum, 0.52);
  float b4 = mix(w2.r / gSum, h4 / hSum, 0.52);
  float b5 = mix(w2.g / gSum, h5 / hSum, 0.52);

  vec3 n0 = unpackNormal(Texel(u_norm0, tuv).rgb);
  vec3 n1 = unpackNormal(sampleNoTile(u_norm1, tuv * 1.15, 0.36));
  vec3 n2 = unpackNormal(sampleNoTile(u_norm2, tuv * 1.08, 0.32));
  vec3 n3 = unpackNormal(sampleNoTile(u_norm3, tuv * 1.12, 0.34));
  vec3 n4 = unpackNormal(Texel(u_norm4, tuv).rgb);
  vec3 n5 = unpackNormal(sampleNoTile(u_norm5, tuv, 0.28));

  vec3 n = normalize(n0 * b0 + n1 * b1 + n2 * b2 + n3 * b3 + n4 * b4 + n5 * b5);

  // Suavizado orgánico de normales PBR en zonas mojadas (reflejo especular de agua sin cuadrícula)
  if (u_wetness > 0.005) {
    float puddle = smoothstep(0.42, 0.78, fbm(uv * 13.0)) * u_wetness;
    n = normalize(mix(n, vec3(0.0, 0.0, 1.0), puddle * 0.58));
  }

  return vec4(n * 0.5 + 0.5, 1.0);
}
