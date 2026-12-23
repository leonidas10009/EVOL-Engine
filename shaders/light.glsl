#pragma language glsl3

// Luz puntual 2-D con normal maps (estilo "deferred").
// Se dibuja un quad del tamaño de la luz con blending aditivo sobre lightCanvas.
//
// La posición de mundo de cada fragmento se reconstruye desde pixcoord (píxel del
// canvas) con la cámara activa. No se usa localPosition porque LÖVE transforma los
// vértices de las primitivas en CPU antes del shader (ya estarían en pantalla).

uniform Image u_normalTex;
uniform vec2 u_normalSize;
uniform vec2 u_lightPos;
uniform vec3 u_lightColor;
uniform float u_lightIntensity;
uniform float u_lightRadius;
uniform vec2 u_lightSpec;    // x = intensidad especular, y = exponente
uniform float u_lightHeight; // altura de la luz como fracción del radio
uniform vec2 u_camOrigin;    // posición de mundo de pixcoord (0, 0)
uniform float u_zoom;
uniform vec3 u_cone;         // direction (xy) and cosine of the half angle
uniform int u_occluderCount;
uniform vec4 u_occluders[12]; // min xy, max xy in world coordinates
uniform float u_occluderOwners[12];
uniform float u_occluderHeights[12];
uniform Image u_ownerTex;
uniform float u_hasOwners;
// Radio del disco de muestreo del área de luz (unidades de mundo) para
// bordes de sombra suaves tipo PCSS-lite; 0 desactiva el suavizado.
uniform float u_softRadius;

#ifdef VERTEX
vec4 position(mat4 clipSpaceFromLocal, vec4 localPosition) {
    return clipSpaceFromLocal * localPosition;
}
#endif

#ifdef PIXEL
vec3 toLinear(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
}

float segmentOcclusion(vec2 lp, vec2 receiver, vec4 box, float height, float lightZ) {
    // Slab intersection on the segment from (lp) to receiver.
    vec2 ray = receiver - lp;
    vec2 parallel = step(abs(ray), vec2(0.00001));
    if ((parallel.x > 0.0 && (lp.x < box.x || lp.x > box.z)) ||
        (parallel.y > 0.0 && (lp.y < box.y || lp.y > box.w))) {
        return 0.0;
    }
    vec2 safeRay = mix(ray, vec2(1.0), parallel);
    vec2 a = (box.xy - lp) / safeRay;
    vec2 b = (box.zw - lp) / safeRay;
    vec2 nearest = mix(min(a, b), vec2(-1.0), parallel);
    vec2 farthest = mix(max(a, b), vec2(2.0), parallel);
    float enter = max(0.0, max(nearest.x, nearest.y));
    float leave = min(0.9999, min(farthest.x, farthest.y));
    if (enter > leave) return 0.0;
    if (height <= 0.0) return 1.0; // Full-height walls.
    return smoothstep(0.0, 7.0, height - lightZ * (1.0 - leave));
}

// PCSS-lite: promedia la oclusión sobre el disco del área de luz (centro más
// cuatro desplazamientos en cruz) para que los bordes de sombra sean suaves
// geométricamente, como happen con una fuente luminosa de tamaño finito.
float softOcclusion(vec2 receiver, vec4 box, float height, float lightZ) {
    float sum = segmentOcclusion(u_lightPos, receiver, box, height, lightZ);
    if (u_softRadius > 0.5) {
        sum += segmentOcclusion(vec2(u_lightPos.x + u_softRadius, u_lightPos.y), receiver, box, height, lightZ);
        sum += segmentOcclusion(vec2(u_lightPos.x - u_softRadius, u_lightPos.y), receiver, box, height, lightZ);
        sum += segmentOcclusion(vec2(u_lightPos.x, u_lightPos.y + u_softRadius), receiver, box, height, lightZ);
        sum += segmentOcclusion(vec2(u_lightPos.x, u_lightPos.y - u_softRadius), receiver, box, height, lightZ);
        sum *= 0.2; // Centro + cuatro muestras: promedio de cinco.
    }
    return clamp(sum, 0.0, 1.0);
}

vec4 effect(vec4 vcolor, Image tex, vec2 texcoord, vec2 pixcoord) {
    vec2 worldPos = pixcoord / u_zoom + u_camOrigin;
    vec2 toLight = u_lightPos - worldPos;
    float dist = length(toLight);
    float t = clamp(1.0 - dist / u_lightRadius, 0.0, 1.0);
    if (t <= 0.0) {
        return vec4(0.0);
    }
    float cone = 1.0;
    if (u_cone.z >= 0.0 && dist > 0.0001) {
        cone = smoothstep(u_cone.z, min(1.0, u_cone.z + 0.08), dot(-toLight / dist, u_cone.xy));
        if (cone <= 0.0) return vec4(0.0);
    }
    vec2 uv = pixcoord / u_normalSize;
    float owner = 0.0;
    if (u_hasOwners > 0.5 && u_occluderCount > 0) {
        owner = dot(floor(Texel(u_ownerTex, uv).rgb * 255.0 + 0.5), vec3(1.0, 256.0, 65536.0));
    }
    float lightZ = max(u_lightHeight, 0.05) * u_lightRadius;
    float visibility = 1.0;
    for (int i = 0; i < u_occluderCount; ++i) {
        if (owner > 0.0 && u_occluderOwners[i] == owner) continue;
        vec4 box = u_occluders[i];
        if (u_occluderHeights[i] <= 0.0 &&
            all(greaterThanEqual(worldPos, box.xy)) && all(lessThanEqual(worldPos, box.zw))) continue;
        visibility = min(visibility, 1.0 - softOcclusion(worldPos, box, u_occluderHeights[i], lightZ));
        if (visibility <= 0.0) return vec4(0.0);
    }

    // Sistema de dispersión atmosférica y atenuación física realista:
    // Combina un núcleo directo de ley cuadrática inversa con un halo de
    // dispersión volumétrica (scattering) que se difumina al alejarse.
    float d = clamp(dist / max(u_lightRadius, 0.001), 0.0, 1.0);
    float window = t * t * (3.0 - 2.0 * t);
    float direct = window / (1.0 + 3.6 * d * d);
    float scatter = exp(-d * 2.6) * window * 0.44;
    float attenuation = direct + scatter;

    vec3 n = Texel(u_normalTex, uv).xyz * 2.0 - 1.0;
    n = normalize(vec3(n.xy, max(n.z, 0.05)));

    // Vector hacia la luz con componente de altura para superficies cenitales.
    vec3 L = normalize(vec3(toLight, lightZ));
    vec3 V = vec3(0.0, 0.0, 1.0);
    vec3 H = normalize(L + V);

    float ndlRaw = max(dot(n, L), 0.0);
    float ndl = clamp(dot(n, L) / (0.32 + 0.68 * L.z), 0.0, 1.15);
    // Difuminado progresivo del relieve de normales conforme la luz se dispersa.
    float softNdl = mix(ndl, 0.48 + 0.52 * ndl, d * 0.45);

    // --- PBR Cook-Torrance GGX Microfacet BRDF ---
    // Rugosidad derivada del exponente especular y suavizada con la distancia (dispersión angular).
    float baseRough = clamp(sqrt(2.0 / (max(u_lightSpec.y, 2.0) + 2.0)), 0.14, 0.85);
    float roughness = mix(baseRough, 0.90, d * 0.55);
    float a = roughness * roughness;
    float a2 = a * a;
    float ndh = max(dot(n, H), 0.0);
    float ndv = max(dot(n, V), 0.001);
    float hdv = max(dot(H, V), 0.0);

    // Distribución GGX (Trowbridge-Reitz)
    float denom = (ndh * ndh * (a2 - 1.0) + 1.0);
    float D = a2 / max(3.14159265 * denom * denom, 0.0001);

    // Geometría Smith-Schlick GGX
    float k = (roughness + 1.0);
    k = (k * k) * 0.125;
    float gv = ndv / (ndv * (1.0 - k) + k);
    float gl = ndlRaw / (ndlRaw * (1.0 - k) + k);
    float G = gv * gl;

    // Fresnel de Schlick (dieléctrico realista F0 = 0.04)
    float F = 0.04 + 0.96 * pow(clamp(1.0 - hdv, 0.0, 1.0), 5.0);

    float spec = (D * G * F) / max(4.0 * ndv * ndlRaw, 0.001);
    spec = clamp(spec * u_lightSpec.x * 1.45, 0.0, 1.8) * smoothstep(0.0, 0.18, ndlRaw) * (1.0 - 0.50 * d);

    // Rim Lighting 2.5D (contorno luminoso físico en bordes con normal inclinada)
    float rim = pow(clamp(1.0 - ndv, 0.0, 1.0), 2.6) * smoothstep(0.05, 0.65, ndl) * 0.34;
    // Fase 5: Subsurface Scattering (SSS) 2D — transmisión translúcida suave (wrap lighting)
    // en bordes orgánicos (vegetación, setas mágicas, telas, slimes).
    float sss = clamp((dot(n, L) + 0.45) / 1.45, 0.0, 1.0) * (1.0 - ndlRaw) * 0.22;

    vec3 linColor = toLinear(u_lightColor);
    // Ligero suavizado cromático en el halo de dispersión lejano.
    vec3 scatterTint = mix(linColor, vec3(dot(linColor, vec3(0.3, 0.59, 0.11))), d * 0.22);

    // Haces volumétricos (in-scattering) a lo largo del rayo cuando hay oclusores:
    // permite ver haces suaves atravesando puertas, columnas y muros.
    float volumetric = 0.0;
    if (u_occluderCount > 0 && visibility > 0.05) {
        float acc = 0.0;
        for (int s = 1; s <= 4; ++s) {
            float f = float(s) * 0.22;
            vec2 samplePos = mix(u_lightPos, worldPos, f);
            float sv = 1.0;
            for (int i = 0; i < u_occluderCount; ++i) {
                if (u_occluderHeights[i] > 0.0) continue;
                sv = min(sv, 1.0 - segmentOcclusion(u_lightPos, samplePos, u_occluders[i], 0.0, lightZ));
                if (sv <= 0.0) break;
            }
            acc += sv * exp(-f * d * 2.2);
        }
        volumetric = (acc * 0.25) * window * 0.16;
    }

    vec3 lighting = linColor * direct * (softNdl + spec + rim + sss)
                  + scatterTint * (scatter * (0.65 + 0.35 * softNdl) + volumetric);
    vec3 color = lighting * u_lightIntensity * cone * visibility;
    return vec4(color, 1.0);
}
#endif
