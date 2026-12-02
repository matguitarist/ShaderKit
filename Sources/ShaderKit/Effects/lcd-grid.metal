// @name Handheld LCD | Écran de console portable
// @summary The gaps between the screen's pixels and their red, green and blue stripes, like a Game Boy Advance screen up close. Best at 4× or more. | Les espaces entre les pixels de l’écran et leurs bandes rouge, verte et bleue, comme l’écran d’une Game Boy Advance vu de près. Idéal à 4× ou plus.
// @credit Written for ShaderKit (MIT)
// @param grid 0 1 0.5 | Grid | Grille
// @param stripes 0 1 0.35 | Colour stripes | Bandes de couleur
// @param brightness 0.8 1.6 1.15 | Brightness | Luminosité

fragment float4 sk_fragment(SKVertex in [[stage_in]], texture2d<float> source [[texture(0)]],
                            constant SKUniforms& u [[buffer(4)]]) {
    const float2 pos = in.uv * u.sourceSize;
    const float2 cell = fract(pos);
    const float2 scale = u.outputSize / u.sourceSize;
    float3 c = sk_to_linear(sk_pixel(source, floor(pos)));

    // About one screen pixel of gap at each cell's top and left, faded out when cells are too small.
    const float2 gap = 1.0 / max(scale, float2(1.0));
    const float2 edge = 1.0 - smoothstep(gap * 0.5, gap * 1.5, cell);
    const float grid = u.params[0] * saturate(min(scale.x, scale.y) - 1.0);
    c *= 1.0 - grid * max(edge.x, edge.y);

    // Red, green and blue thirds; their average stays 1 so the picture keeps its brightness.
    const float3 stripe = float3(step(cell.x, 1.0 / 3.0),
                                 step(1.0 / 3.0, cell.x) * step(cell.x, 2.0 / 3.0),
                                 step(2.0 / 3.0, cell.x));
    const float stripes = u.params[1] * saturate(scale.x - 2.0);
    c *= mix(float3(1.0), stripe * 2.4 + 0.2, stripes);
    return float4(sk_to_display(c * u.params[2]), 1.0);
}
