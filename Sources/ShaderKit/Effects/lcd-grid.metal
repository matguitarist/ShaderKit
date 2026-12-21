// @name Handheld LCD | Écran de console portable
// @summary The gaps between the screen's pixels and their red, green and blue stripes, like a Game Boy Advance screen up close. Best at 4× or more. | Les espaces entre les pixels de l’écran et leurs bandes rouge, verte et bleue, comme l’écran d’une Game Boy Advance vu de près. Idéal à 4× ou plus.
// @credit Written for ShaderKit (MIT)
// @param grid 0 1 0.5 | Grid | Grille
// @param stripes 0 1 0.35 | Color stripes | Bandes de couleur
// @param brightness 0.8 1.6 1.15 | Brightness | Luminosité

fragment float4 sk_fragment(SKVertex in [[stage_in]], texture2d<float> source [[texture(0)]],
                            constant SKUniforms& u [[buffer(4)]]) {
    const float2 pos = in.uv * u.sourceSize;
    const float2 scale = u.outputSize / u.sourceSize;
    float3 c = sk_to_linear(sk_pixel(source, floor(pos))) * u.params[2];

    // One screen pixel of gap at each cell's top and left, faded out when cells are too small. Gap and
    // stripes are measured by how much of this screen pixel they cover, so no colour gets more than
    // its share whatever the scale.
    const float gap = 1.0 / max(scale.x, 1.0);
    const float2 gap_here = sk_gap(pos, scale);
    const float gap_x = gap_here.x, gap_y = gap_here.y;

    // Red, green and blue share the cell beside the gap; their average is 1. A bright colour gets a
    // weaker stripe: its lit third (1.6 brighter at full strength) would pass white and lose its share.
    const float third = (1.0 - gap) / 3.0;
    const float3 low = gap + third * float3(0.0, 1.0, 2.0);
    const float3 stripe = sk_covered(pos.x - 0.5 / scale.x, pos.x + 0.5 / scale.x, low, low + third);
    const float3 room = saturate((1.0 / max(c, float3(1e-4)) - 1.0) / 1.6);
    const float3 stripes = min(float3(u.params[1] * saturate(scale.x - 2.0)), room);
    const float3 lit = mix(float3(1.0 - gap_x), stripe * 2.4 + 0.2 * (1.0 - gap_x), stripes);
    const float dark = 1.0 - u.params[0];
    c *= mix(lit + gap_x * dark, (lit + gap_x) * dark, gap_y);
    return float4(sk_to_display(c), 1.0);
}
