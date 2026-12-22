#pragma language glsl3

uniform float u_progress;

vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 pixel) {
    float r = length(uv * 2.0 - 1.0);
    float thickness = mix(0.13, 0.035, u_progress);
    float ring = 1.0 - smoothstep(thickness * 0.35, thickness, abs(r - 0.79));
    return vec4(tint.rgb, tint.a * ring);
}
