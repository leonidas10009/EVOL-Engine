// JFA Step Pass: propaga la semilla más cercana en O(log N) pasadas ping-pong.
#pragma language glsl3

uniform vec2 u_texelSize;
uniform float u_step;

vec4 effect(vec4 color, Image prevTex, vec2 uv, vec2 sc) {
    vec2 bestSeed = vec2(-1.0);
    float bestDist = 1e9;

    for (int y = -1; y <= 1; ++y) {
        for (int x = -1; x <= 1; ++x) {
            vec2 sampleUv = uv + vec2(float(x), float(y)) * u_step * u_texelSize;
            vec2 seed = Texel(prevTex, clamp(sampleUv, vec2(0.0), vec2(1.0))).rg;
            if (seed.x >= 0.0) {
                vec2 d = seed - uv;
                float dist2 = dot(d, d);
                if (dist2 < bestDist) {
                    bestDist = dist2;
                    bestSeed = seed;
                }
            }
        }
    }
    return vec4(bestSeed.x, bestSeed.y, sqrt(min(bestDist, 1.0)), 1.0);
}
