#pragma language glsl3

uniform Image u_albedo;
uniform float u_mapped;
uniform vec2 u_uvScale;

vec4 effect(vec4 vertex, Image tex, vec2 uv, vec2 pixel) {
    float coverage = Texel(u_albedo, uv * u_uvScale).a * vertex.a;
    vec3 n = vec3(0.0, 0.0, 1.0);
    if (u_mapped > 0.5) {
        n = Texel(tex, uv).rgb * 2.0 - 1.0;
        // SpriteBatch colors encode the world rotation of each sprite.
        vec2 rotation = normalize((vertex.rg * 255.0 - 128.0) / 127.0);
        n.xy = vec2(n.x * rotation.x - n.y * rotation.y, n.x * rotation.y + n.y * rotation.x);
    }
    return vec4(n * 0.5 + 0.5, coverage);
}
