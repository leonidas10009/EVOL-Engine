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
uniform float time;

vec3 aces(vec3 x) {
    // Ajuste de Narkowicz (2015).
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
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

    if (bloomStrength > 0.0) {
        hdr += Texel(bloomTex, p).rgb * bloomStrength / max(bloomLevels, 1.0);
    }

    vec3 c = pow(aces(hdr * exposure), vec3(1.0 / 2.2));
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
