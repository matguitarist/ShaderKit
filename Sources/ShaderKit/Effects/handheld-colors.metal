// @name Handheld colors | Couleurs de console portable
// @summary The muted, slightly dark colors of a Game Boy Advance screen, which games were drawn for. | Les couleurs atténuées et un peu sombres de l’écran d’une Game Boy Advance, pour lequel les jeux ont été dessinés.
// @credit Written for ShaderKit (MIT)
// @param muting 0 1 0.7 | Muted colors | Couleurs atténuées
// @param darkness 0 1 0.2 | Darkness | Obscurité
// @param grid 0 1 0.2 | Grid | Grille

fragment float4 sk_fragment(SKVertex in [[stage_in]], texture2d<float> source [[texture(0)]],
                            constant SKUniforms& u [[buffer(4)]]) {
    const float2 pos = in.uv * u.sourceSize;
    float3 c = sk_to_linear(sk_pixel(source, floor(pos)));

    // The screen's filters leaked: each color lights its neighbours too. Each row adds up to 1, so grey stays grey.
    const float3 leaked = float3(dot(c, float3(0.78, 0.17, 0.05)),
                                 dot(c, float3(0.10, 0.72, 0.18)),
                                 dot(c, float3(0.12, 0.23, 0.65)));
    c = mix(c, leaked, u.params[0]);
    c = pow(c, float3(1.0 + 0.4 * u.params[1]));   // darker middle tones, the same black and white

    const float2 gap = sk_gap(pos, u.outputSize / u.sourceSize);
    c *= 1.0 - u.params[2] * (1.0 - (1.0 - gap.x) * (1.0 - gap.y));
    return float4(sk_to_display(c), 1.0);
}
