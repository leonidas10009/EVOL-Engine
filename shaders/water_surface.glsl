// Shader GLSL dedicado de Agua Estilizada PBR para EVOL Engine (reutilizable en cualquier sprite/charco/estanque).
// Respeta al píxel la silueta alfa del sprite pintado a mano (sin bordes rectangulares) y añade:
//   1. Distorsión orgánica de flujo en dos capas (sin cuadrículas).
//   2. Caústicas animadas tipo Voronoi refractadas bajo la superficie.
//   3. Absorción de profundidad + brillo/espuma suave siguiendo el contorno real del sprite.
//   4. Reflejo especular dinámico de las 4 luces más cercanas + Fresnel.
//   5. Ondas expansivas interactivas al pisar el agua (u_ripplePos / u_rippleAge).

extern float  u_time;
extern vec2   u_worldPos;      // Centro del cuerpo de agua en coordenadas de mundo
extern vec2   u_worldSize;     // Tamaño en píxeles de mundo del cuerpo de agua
extern vec3   u_waterTint;     // Tinte ambiental del agua
extern float  u_caustics;      // Intensidad de caústicas (0..1)
extern float  u_depthDarken;   // Oscurecimiento hacia el centro (profundidad)
extern number u_lightCount;
extern vec4   u_lightPos[4];   // xy = world pos, z = radius, w = intensity
extern vec3   u_lightCol[4];
extern number u_rippleCount;
extern vec2   u_ripplePos[4];  // posición en mundo de cada onda al pisar
extern float  u_rippleAge[4];  // progreso 0..1 de cada onda

float hash21(vec2 p) {
  p = fract(p * vec2(127.1, 311.7));
  p += dot(p, p + 34.5);
  return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.xx + p3.yz) * p3.zy);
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

// Caústicas Voronoi ligeras (distancia al segundo punto más cercano - más cercano)
float voronoiCaustics(vec2 p, float t) {
  vec2 n = floor(p);
  vec2 f = fract(p);
  float md1 = 8.0;
  float md2 = 8.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 g = vec2(float(i), float(j));
      vec2 o = hash22(n + g);
      o = 0.5 + 0.42 * sin(t * 1.45 + 6.2831 * o);
      vec2 r = g + o - f;
      float d = dot(r, r);
      if (d < md1) { md2 = md1; md1 = d; }
      else if (d < md2) { md2 = d; }
    }
  }
  return smoothstep(0.18, 0.0, sqrt(md2) - sqrt(md1));
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  vec4 base = Texel(tex, uv);
  if (base.a <= 0.02) return vec4(0.0);

  vec2 wPos = u_worldPos + (uv - 0.5) * u_worldSize;

  // 1. Ondas interactivas al pisar (deforman reflejos y caústicas desde los pies)
  float rippleWave = 0.0;
  vec2 rippleOffset = vec2(0.0);
  int rCount = int(u_rippleCount + 0.5);
  for (int i = 0; i < 4; i++) {
    if (i >= rCount) break;
    float age = u_rippleAge[i];
    vec2 dVec = wPos - u_ripplePos[i];
    float dist = length(dVec);
    float radius = age * 68.0 + 4.0;
    float band = exp(-pow((dist - radius) * 0.16, 2.0)) * (1.0 - age);
    float ring = sin((dist - radius) * 0.55) * band;
    rippleWave += band;
    if (dist > 0.01) rippleOffset += (dVec / dist) * ring * 0.012;
  }

  // 2. Flujo orgánico dual (sin cuadrícula)
  vec2 flow1 = vec2(u_time * 0.14, u_time * 0.09);
  vec2 flow2 = vec2(-u_time * 0.10, u_time * 0.13);
  float n1 = vnoise(wPos * 0.045 + flow1 + rippleOffset * 18.0);
  float n2 = vnoise(wPos * 0.085 + flow2 - rippleOffset * 14.0);
  float wave = n1 * 0.60 + n2 * 0.40;

  // 3. Estimación de orilla vs centro usando el alfa del sprite vecino (espuma y profundidad)
  vec2 e = vec2(0.028, 0.028);
  float edgeMin = min(
    min(Texel(tex, clamp(uv + vec2(e.x, 0.0), 0.0, 1.0)).a, Texel(tex, clamp(uv - vec2(e.x, 0.0), 0.0, 1.0)).a),
    min(Texel(tex, clamp(uv + vec2(0.0, e.y), 0.0, 1.0)).a, Texel(tex, clamp(uv - vec2(0.0, e.y), 0.0, 1.0)).a)
  );
  float shore = clamp((base.a - edgeMin) * 1.8, 0.0, 1.0);
  float depth = smoothstep(0.0, 0.65, edgeMin);

  // Color base del sprite pintado a mano + absorción por profundidad + tinte del bioma
  vec3 waterCol = base.rgb * u_waterTint * mix(1.0, 1.0 - u_depthDarken * 0.32, depth);

  // 4. Caústicas animadas Voronoi suaves dentro del agua
  if (u_caustics > 0.01) {
    float caust = voronoiCaustics(wPos * 0.042 + rippleOffset * 25.0, u_time);
    waterCol += vec3(0.28, 0.46, 0.58) * caust * u_caustics * depth * 0.42;
  }

  // 5. Reflejo especular dinámico de las luces cercanas (hogueras, linterna, cristales)
  vec3 reflectLight = vec3(0.0);
  int lCount = int(u_lightCount + 0.5);
  for (int i = 0; i < 4; i++) {
    if (i >= lCount) break;
    vec4 lp = u_lightPos[i];
    float d = length(wPos - lp.xy);
    float att = clamp(1.0 - d / max(1.0, lp.z * 1.15), 0.0, 1.0);
    att = att * att;
    float glint = pow(clamp(wave + rippleWave * 0.35, 0.0, 1.0), 3.2) * 0.72 + 0.28;
    reflectLight += u_lightCol[i] * att * lp.w * glint * 0.58;
  }
  waterCol += reflectLight;

  // Espuma animada en orilla (Shoreline Foam) + reflejo difuso de nubes + destellos (glints) + ondas de pisada
  float foamWave = smoothstep(0.38, 0.78, wave + shore * 0.45);
  waterCol = mix(waterCol, vec3(0.85, 0.94, 0.98), shore * foamWave * 0.52);
  float cloudSheen = vnoise(wPos * 0.012 + vec2(u_time * 0.07, u_time * 0.05));
  waterCol += vec3(0.09, 0.14, 0.18) * smoothstep(0.48, 0.85, cloudSheen) * depth;
  float glint = smoothstep(0.86, 0.96, vnoise(wPos * 0.095 + vec2(u_time * 0.80, -u_time * 0.45))) * depth;
  waterCol += vec3(0.75, 0.90, 1.0) * glint * 0.50;
  waterCol += vec3(0.55, 0.76, 0.92) * rippleWave * 0.52;

  return vec4(waterCol, base.a) * color;
}
