// @name Arcade CRT | Écran cathodique d’arcade
// @summary Sharp scanlines and a fine aperture grille, like an arcade monitor. | Des lignes de balayage nettes et une grille fine, comme un moniteur d’arcade.
// @credit Written for ShaderKit (MIT)
// @param scanlines 0 1 0.7 | Scanlines | Lignes de balayage
// @param mask 0 1 0.35 | Aperture grille | Grille d’ouverture
// @param curvature 0 0.2 0.04 | Curvature | Courbure
// @param sharpness 0 1 0.6 | Sharpness | Netteté
// @param brightness 1 2 1.25 | Brightness | Luminosité

fragment float4 sk_fragment(SKVertex in [[stage_in]], texture2d<float> source [[texture(0)]],
                            constant SKUniforms& u [[buffer(4)]]) {
    float2 uv = in.uv;
    const float curvature = u.params[2];
    float border = 1.0;
    if (curvature > 0.0) {
        float2 c = uv * 2.0 - 1.0;
        c *= 1.0 + c.yx * c.yx * curvature;
        uv = c * 0.5 + 0.5;
        if (any(uv < 0.0) || any(uv > 1.0)) return float4(0.0, 0.0, 0.0, 1.0);
        const float2 e = smoothstep(0.0, 0.006, uv) * smoothstep(0.0, 0.006, 1.0 - uv);
        border = e.x * e.y;
    }
    const float2 pos = uv * u.sourceSize - 0.5;
    const float2 base = floor(pos);
    const float2 f = pos - base;
    const float fx = saturate((f.x - 0.5) * (1.0 + u.params[3] * 4.0) + 0.5);

    const float3 row0 = mix(sk_to_linear(sk_pixel(source, base)),
                            sk_to_linear(sk_pixel(source, base + float2(1, 0))), fx);
    const float3 row1 = mix(sk_to_linear(sk_pixel(source, base + float2(0, 1))),
                            sk_to_linear(sk_pixel(source, base + float2(1, 1))), fx);
    const float strength = u.params[0];
    const float w0 = sk_beam(f.y, row0, strength), w1 = sk_beam(1.0 - f.y, row1, strength);
    const float3 lit = row0 * w0 + row1 * w1;
    float3 c = mix(lit / max(w0 + w1, 1e-4), lit, strength);

    float3 grille = float3(0.6);
    grille[uint(in.position.x) % 3u] = 1.4;
    c *= mix(float3(1.0), grille, u.params[1]);
    return float4(sk_to_display(c * u.params[4] * border), 1.0);
}
