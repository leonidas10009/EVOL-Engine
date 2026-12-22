#pragma language glsl3

uniform Image u_light;
uniform Image u_emission;
uniform vec3 u_ambient;
uniform float u_emissionIntensity;
uniform float u_extract;
uniform vec2 u_blurStep;

#ifdef PIXEL
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 coord) {
    if (u_extract > 0.5) {
        vec3 diffuse = pow(max(Texel(tex, uv).rgb, vec3(0.0)), vec3(2.2));
        vec3 emission = pow(max(Texel(u_emission, uv).rgb, vec3(0.0)), vec3(2.2));
        vec3 lit = diffuse * (u_ambient + Texel(u_light, uv).rgb) + emission * u_emissionIntensity;
        return vec4(max(lit - vec3(0.65), vec3(0.0)), 1.0);
    }
    vec3 blurred = Texel(tex, uv).rgb * 0.227027;
    blurred += (Texel(tex, uv + u_blurStep * 1.384615).rgb +
                Texel(tex, uv - u_blurStep * 1.384615).rgb) * 0.316216;
    blurred += (Texel(tex, uv + u_blurStep * 3.230769).rgb +
                Texel(tex, uv - u_blurStep * 3.230769).rgb) * 0.070270;
    return vec4(blurred, 1.0);
}
#endif
