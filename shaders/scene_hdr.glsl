#pragma language glsl3

// Composición de la escena en espacio lineal HDR.
// Sustituye la rama final de combine.glsl cuando el posprocesado está activo:
// guarda en un canvas el color lineal (sin tone mapping) para encadenar bloom,
// LUT y acabado antes de presentar en pantalla.

uniform Image u_diffuseTex;
uniform Image u_lightTex;
uniform Image u_emissionTex;
uniform Image u_radianceTex;
uniform vec3 u_ambient;
uniform float u_emissionIntensity;
uniform float u_radianceStrength;
uniform vec2 u_canvasSize;

vec3 toLinear(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
}

#ifdef PIXEL
vec4 effect(vec4 vcolor, Image tex, vec2 texcoord, vec2 pixcoord) {
    vec2 uv = pixcoord / u_canvasSize;
    vec3 diffuse = toLinear(Texel(u_diffuseTex, uv).rgb);
    vec3 light = Texel(u_lightTex, uv).rgb;
    vec3 emission = toLinear(Texel(u_emissionTex, uv).rgb);

    vec3 radiance = vec3(0.0);
    if (u_radianceStrength > 0.0) {
        radiance = clamp(Texel(u_radianceTex, uv).rgb, vec3(0.0), vec3(1.0)) * u_radianceStrength;
    }

    vec3 color = diffuse * (u_ambient + light + radiance) + emission * u_emissionIntensity;
    return vec4(max(color, vec3(0.0)), 1.0);
}
#endif
