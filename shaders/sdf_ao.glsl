// Distance Field Ambient Occlusion (DFAO) a partir del SDF generado por JFA.
#pragma language glsl3

uniform float u_aoRadius;   // radio de oclusión en unidades UV (ej. 0.045)
uniform float u_aoStrength; // intensidad de oscurecimiento (ej. 0.42)

vec4 effect(vec4 color, Image sdfTex, vec2 uv, vec2 sc) {
    vec3 data = Texel(sdfTex, uv).rgb;
    if (data.x < 0.0) return vec4(1.0, 1.0, 1.0, 1.0);
    float dist = data.z;
    // Oclusión suave cerca de las bases y esquinas de muros/oclusores
    float ao = smoothstep(0.0, max(u_aoRadius, 0.001), dist);
    float shade = mix(1.0 - u_aoStrength, 1.0, ao);
    return vec4(shade, shade, shade, 1.0);
}
