#pragma language glsl3

vec4 effect(vec4 vertex, Image tex, vec2 uv, vec2 pixel) {
    if (Texel(tex, uv).a * vertex.a < 0.5) discard;
    return vec4(vertex.rgb, 1.0);
}
