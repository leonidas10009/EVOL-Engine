// Fase 3: Shader de charcos húmedos y reflejos planares con ondas de lluvia (EVOL Engine).
// Simula superficie de agua reflectante con ondas concéntricas animadas, Fresnel
// y reflejo especular de luces cálidas/mágicas en tiempo real.
#pragma language glsl3

extern float u_time;
extern float u_rain;      // 0 = charco calmo, 1 = ondas activas de lluvia
extern vec3  u_lightTint; // tinte reflejado de la luz dominante (fuego/portal)

float hash21(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 34.5);
    return fract(p.x * p.y);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
    vec2 p = (uv - 0.5) * 2.0;
    float r = length(p);
    // Borde orgánico ondulado para el charco
    float edgeNoise = sin(atan(p.y, p.x) * 4.0 + 0.8) * 0.10 + cos(atan(p.y, p.x) * 7.0) * 0.05;
    float mask = smoothstep(0.92 + edgeNoise, 0.52 + edgeNoise, r);
    if (mask <= 0.001) return vec4(0.0);

    // Ondas suaves + gotas de lluvia concéntricas
    float wave = sin(p.x * 14.0 + u_time * 2.4) * cos(p.y * 12.0 - u_time * 1.9) * 0.5 + 0.5;
    float ripple = 0.0;
    if (u_rain > 0.05) {
        vec2 g = floor(uv * 3.0);
        vec2 f = fract(uv * 3.0) - 0.5;
        float t = fract(u_time * 0.9 + hash21(g));
        float d = length(f);
        ripple = smoothstep(0.06, 0.0, abs(d - t * 0.45)) * (1.0 - t) * u_rain;
    }

    // Reflejo estilizado tipo SSR: cielo nocturno + tinte de antorchas/portal + Fresnel en el borde
    float fresnel = mix(0.28, 0.85, smoothstep(0.2, 0.9, r));
    vec3 skyReflect = mix(vec3(0.06, 0.11, 0.22), u_lightTint * 0.85, wave * 0.55 + 0.25);
    vec3 highlight = (u_lightTint + vec3(0.35)) * (pow(wave, 5.0) * 0.45 + ripple * 0.85);
    vec3 finalCol = skyReflect + highlight;

    return vec4(finalCol, mask * fresnel * 0.52) * color;
}
