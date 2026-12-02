// @name Living room TV | Téléviseur du salon
// @summary A soft picture with gentle scanlines, a little colour bleed and dark corners, like a TV from the time. | Une image douce avec des lignes discrètes, un peu de bavure de couleur et des coins sombres, comme un téléviseur de l’époque.
// @credit Written for ShaderKit (MIT)
// @param scanlines 0 1 0.35 | Scanlines | Lignes de balayage
// @param blur 0 1 0.6 | Softness | Douceur
// @param bleed 0 1 0.4 | Colour bleed | Bavure de couleur
// @param mask 0 1 0.2 | Shadow mask | Masque
// @param vignette 0 1 0.35 | Dark corners | Coins sombres

static float3 tv_row(texture2d<float> source, float x, float y, float radius, float bleed, float2 px) {
    float3 sum = float3(0.0);
    float total = 0.0;
    for (int k = -2; k <= 2; ++k) {
        const float w = exp(-0.5 * float(k * k));
        const float xk = x + float(k) * radius * px.x;
        float3 c = sk_to_linear(source.sample(sk_linear, float2(xk, y)).rgb);
        c.r = sk_to_linear(source.sample(sk_linear, float2(xk - bleed * px.x, y)).rgb).r;
        sum += c * w;
        total += w;
    }
    return sum / total;
}

fragment float4 sk_fragment(SKVertex in [[stage_in]], texture2d<float> source [[texture(0)]],
                            constant SKUniforms& u [[buffer(4)]]) {
    const float2 px = 1.0 / u.sourceSize;
    const float radius = u.params[1] * 0.8, bleed = u.params[2] * 0.9;
    const float y = in.uv.y * u.sourceSize.y - 0.5;
    const float base = floor(y), f = y - base;
    const float3 row0 = tv_row(source, in.uv.x, (base + 0.5) * px.y, radius, bleed, px);
    const float3 row1 = tv_row(source, in.uv.x, (base + 1.5) * px.y, radius, bleed, px);
    const float strength = u.params[0];
    const float w0 = sk_beam(f, row0, strength), w1 = sk_beam(1.0 - f, row1, strength);
    const float3 lit = row0 * w0 + row1 * w1;
    float3 c = mix(lit / max(w0 + w1, 1e-4), lit, strength);

    float3 slot = float3(0.7);
    slot[(uint(in.position.x) + (uint(in.position.y) / 3u) % 2u) % 3u] = 1.3;
    c *= mix(float3(1.0), slot, u.params[3]);

    const float2 v = in.uv * (1.0 - in.uv);
    c *= mix(1.0, pow(saturate(16.0 * v.x * v.y), 0.35), u.params[4]);
    return float4(sk_to_display(c * (1.0 + strength * 0.25)), 1.0);
}
