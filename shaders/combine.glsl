#pragma language glsl3

// Pasada final: albedo * (ambiente + luz acumulada) + emisión, con tone mapping.
// debugMode: 0 final, 1 albedo, 2 normales, 3 luz acumulada, 4 emisión.

uniform Image u_diffuseTex;
uniform Image u_normalTex;
uniform Image u_lightTex;
uniform Image u_emissionTex;

uniform vec3 u_ambient;          // luz ambiental en espacio lineal
uniform float u_exposure;
uniform float u_emissionIntensity;
uniform float u_vignette;
uniform float u_debugMode;
uniform vec2 u_canvasSize;
uniform Image u_bloomTex;
uniform float u_bloomStrength;
uniform Image u_radianceTex;
uniform float u_radianceStrength;

vec3 toLinear(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
}

vec3 toSrgb(vec3 c) {
    return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
}

// Aproximación de ACES (Narkowicz 2015): comprime luces HDR con buen contraste.
vec3 tonemap(vec3 x) {
    const float a = 2.51;
    const float b = 0.03;
    const float c = 2.43;
    const float d = 0.59;
    const float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

#ifdef PIXEL
vec4 effect(vec4 vcolor, Image tex, vec2 texcoord, vec2 pixcoord) {
    vec2 uv = pixcoord / u_canvasSize;
    vec3 diffuse = Texel(u_diffuseTex, uv).rgb;
    vec3 normal = Texel(u_normalTex, uv).rgb;
    vec3 light = Texel(u_lightTex, uv).rgb;
    vec3 emission = Texel(u_emissionTex, uv).rgb;

    if (u_debugMode > 0.5 && u_debugMode < 1.5) {
        return vec4(diffuse, 1.0);
    }
    if (u_debugMode > 1.5 && u_debugMode < 2.5) {
        return vec4(normal, 1.0);
    }
    if (u_debugMode > 2.5 && u_debugMode < 3.5) {
        return vec4(toSrgb(tonemap(light * 0.85)), 1.0);
    }
    if (u_debugMode > 3.5) {
        return vec4(emission, 1.0);
    }

    vec3 radiance = vec3(0.0);
    if (u_radianceStrength > 0.0) {
        radiance = clamp(Texel(u_radianceTex, uv).rgb, vec3(0.0), vec3(1.0)) * u_radianceStrength;
    }
    vec3 lit = toLinear(diffuse) * (u_ambient + light + radiance);
    lit += toLinear(emission) * u_emissionIntensity;
    if (u_bloomStrength > 0.0) {
        lit += Texel(u_bloomTex, uv).rgb * u_bloomStrength;
    }

    // Viñeta suave en espacio lineal.
    vec2 q = uv - 0.5;
    float vig = clamp(1.0 - dot(q, q) * u_vignette, 0.0, 1.0);
    lit *= vig;

    vec3 mapped = tonemap(lit * u_exposure);
    return vec4(toSrgb(mapped), 1.0);
}
#endif
