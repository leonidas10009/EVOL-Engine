#pragma language glsl3

uniform Image u_albedo;
uniform vec2 u_uvScale;
uniform float u_emissive;
uniform float u_outsideAlbedo;

vec4 effect(vec4 vertex, Image tex, vec2 uv, vec2 pixel) {
    float coverage = Texel(u_albedo, uv * u_uvScale).a * vertex.a;
    vec3 glow = Texel(tex, uv).rgb * vertex.rgb * u_emissive;
    // Effects like flame can emit outside the solid sprite without hiding what is behind.
    return vec4(glow * mix(coverage, vertex.a, u_outsideAlbedo), coverage);
}
