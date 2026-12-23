#pragma language glsl3

// Pase final de posproceso (aportado de motor_gfx):
// distorsión en espacio de pantalla -> aberración cromática -> bloom HDR ->
// exposición -> ACES -> gamma -> LUT 3D en tira -> viñeta suave -> grano.

uniform Image bloomTex;
uniform Image distortTex;
uniform Image lutTex;
uniform vec2 resolution;
uniform float bloomStrength;
uniform float bloomLevels;
uniform float exposure;
uniform float lutMix;
uniform float vignette;
uniform float grain;
uniform float aberration;
uniform float useDistort;
uniform float dofStrength; // Profundidad de campo 2.5D (Tilt-Shift HD-2D, 0 = desactivado)
uniform float time;

vec3 agxDefaultContrastApprox(vec3 x) {
    vec3 x2 = x * x;
    vec3 x4 = x2 * x2;
    return + 15.5     * x4 * x2
           - 40.14    * x4 * x
           + 31.96    * x4
           - 6.868    * x2 * x
           + 0.4298   * x2
           + 0.1191   * x
           - 0.00232;
}

vec3 agx(vec3 val) {
    // AgX Filmic Tone Mapping (inset -> log2 -> curva polinómica -> outset).
    // Comprime picos HDR de fuego y magia sin virar colores ni quemar brillos.
    const mat3 agx_mat = mat3(
        0.842479062253094,  0.0423282422610123, 0.0423756549057051,
        0.0784335999999992, 0.878468636469772,  0.0784336,
        0.0792237451477643, 0.0791661274605434, 0.879142973793104
    );
    const mat3 agx_mat_inv = mat3(
        1.19687900512017,   -0.0528968517574562, -0.0529716355144438,
        -0.0980208811401368, 1.15190312990417,   -0.0980434501171241,
        -0.0990297440797205, -0.0989611768448433, 1.15107367264116
    );
    const float min_ev = -12.47393;
    const float max_ev = 4.026069;

    vec3 v = agx_mat * max(val, vec3(1e-6));
    v = clamp(log2(v), min_ev, max_ev);
    v = (v - min_ev) / (max_ev - min_ev);
    v = agxDefaultContrastApprox(v);
    v = agx_mat_inv * v;
    v = clamp(v, 0.0, 1.0);
    // AgX Punchy Look (estilo Blender 4): conserva negros nocturnos profundos y riqueza cromática.
    float luma = dot(v, vec3(0.2126, 0.7152, 0.0722));
    v = pow(max(v, vec3(0.0)), vec3(1.28));
    v = mix(vec3(pow(max(luma, 0.0), 1.28)), v, 1.26);
    return clamp(v, 0.0, 1.0);
}

vec3 lutLookup(vec3 c) {
    // Tira 1024x32: 32 cortes a lo largo del azul.
    float b = c.b * 31.0;
    float b0 = floor(b);
    float b1 = min(b0 + 1.0, 31.0);
    float x = (c.r * 31.0 + 0.5) / 1024.0;
    float y = (c.g * 31.0 + 0.5) / 32.0;
    vec3 a = Texel(lutTex, vec2(x + b0 / 32.0, y)).rgb;
    vec3 d = Texel(lutTex, vec2(x + b1 / 32.0, y)).rgb;
    return mix(a, d, b - b0);
}

#ifdef PIXEL
vec4 effect(vec4 color, Image sceneTex, vec2 uv, vec2 sc) {
    vec2 p = uv;
    if (useDistort > 0.5) {
        p += Texel(distortTex, uv).rg / resolution;
    }

    // Aberración cromática radial: R y B se desplazan en sentidos opuestos.
    vec2 ca = (uv - 0.5) * aberration / resolution.x * 2.0;
    vec3 hdr = vec3(Texel(sceneTex, p + ca).r, Texel(sceneTex, p).g, Texel(sceneTex, p - ca).b);

    // Fase 4: Profundidad de campo 2.5D (Tilt-Shift bokeh suave en bandas superior/inferior).
    if (dofStrength > 0.001) {
        float coc = smoothstep(0.24, 0.52, abs(uv.y - 0.5)) * dofStrength;
        if (coc > 0.001) {
            vec2 px = (vec2(2.6, 2.6) * coc) / resolution;
            vec3 blur = hdr
              + Texel(sceneTex, p + vec2( px.x,  px.y)).rgb
              + Texel(sceneTex, p + vec2(-px.x,  px.y)).rgb
              + Texel(sceneTex, p + vec2( px.x, -px.y)).rgb
              + Texel(sceneTex, p + vec2(-px.x, -px.y)).rgb;
            hdr = mix(hdr, blur * 0.2, clamp(coc * 0.85, 0.0, 0.85));
        }
    }

    if (bloomStrength > 0.0) {
        hdr += Texel(bloomTex, p).rgb * bloomStrength / max(bloomLevels, 1.0);
    }

    // AgX ya devuelve valores en espacio sRGB (no aplicar doble gamma 1/2.2).
    vec3 c = agx(hdr * exposure);
    if (lutMix > 0.0) {
        c = mix(c, lutLookup(clamp(c, 0.0, 1.0)), lutMix);
    }

    vec2 q = uv - 0.5;
    c *= 1.0 - vignette * smoothstep(0.2, 0.75, dot(q, q) * 2.0);

    float noise = fract(sin(dot(sc + fract(time) * 100.0, vec2(12.9898, 78.233))) * 43758.5453);
    c += (noise - 0.5) * grain;
    return vec4(clamp(c, 0.0, 1.0), 1.0);
}
#endif
