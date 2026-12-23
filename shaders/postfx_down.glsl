#pragma language glsl3

// Reducción de bloom: filtro de 13 tomas (Jimenez / motor_gfx).
// En la primera pasada aplica el umbral con rodilla suave sobre la escena HDR;
// las pasadas siguientes solo reducen los mips ya extraídos.

uniform vec2 texel;
uniform float threshold;
uniform float softness;

#ifdef PIXEL
vec4 effect(vec4 color, Image t, vec2 uv, vec2 sc) {
    #define T(x, y) Texel(t, uv + texel * vec2(x, y)).rgb
    vec3 o = T(0.0, 0.0) * 0.125;
    o += (T(-2.0, -2.0) + T(2.0, -2.0) + T(-2.0, 2.0) + T(2.0, 2.0)) * 0.03125;
    o += (T(0.0, -2.0) + T(-2.0, 0.0) + T(2.0, 0.0) + T(0.0, 2.0)) * 0.0625;
    o += (T(-1.0, -1.0) + T(1.0, -1.0) + T(-1.0, 1.0) + T(1.0, 1.0)) * 0.125;
    o = max(o, vec3(0.0));
    if (threshold > 0.0) {
        float knee = max(softness, 0.0001);
        vec3 soft = clamp(o - threshold + knee, vec3(0.0), vec3(2.0 * knee));
        soft = soft * soft / (4.0 * knee + 0.0001);
        o = max(soft, o - threshold);
    }
    return vec4(max(o, vec3(0.0001)), 1.0);
}
#endif
