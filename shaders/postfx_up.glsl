#pragma language glsl3

// Ampliación de bloom: filtro tienda 3x3. Se dibuja con mezcla aditiva sobre el
// mip inmediatamente mayor, de modo que el mip 1 acumula toda la pirámide.

uniform vec2 texel;

#ifdef PIXEL
vec4 effect(vec4 color, Image t, vec2 uv, vec2 sc) {
    #define T(x, y) Texel(t, uv + texel * vec2(x, y)).rgb
    vec3 o = T(0.0, 0.0) * 4.0;
    o += (T(0.0, -1.0) + T(-1.0, 0.0) + T(1.0, 0.0) + T(0.0, 1.0)) * 2.0;
    o += T(-1.0, -1.0) + T(1.0, -1.0) + T(-1.0, 1.0) + T(1.0, 1.0);
    return vec4(o / 16.0, 1.0);
}
#endif
