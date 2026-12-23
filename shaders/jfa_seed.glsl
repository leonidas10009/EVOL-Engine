// JFA Seed Pass: convierte una máscara binaria de oclusores en semillas UV para Jump Flood.
#pragma language glsl3

vec4 effect(vec4 color, Image maskTex, vec2 uv, vec2 sc) {
    float solid = Texel(maskTex, uv).r;
    if (solid > 0.5) {
        return vec4(uv.x, uv.y, 0.0, 1.0);
    }
    return vec4(-1.0, -1.0, 0.0, 1.0);
}
