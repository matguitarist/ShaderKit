// @name Living room TV | Téléviseur du salon
// @summary A soft picture with gentle scanlines, a little color bleed and dark corners, like a TV from the time. | Une image douce avec des lignes discrètes, un peu de bavure de couleur et des coins sombres, comme un téléviseur de l’époque.
// @credit Written for ShaderKit (MIT)
// @param scanlines 0 1 0.35 | Scanlines | Lignes de balayage
// @param blur 0 1 0.6 | Softness | Douceur
// @param bleed 0 1 0.4 | Color bleed | Bavure de couleur
// @param mask 0 1 0.2 | Shadow mask | Masque
// @param vignette 0 1 0.35 | Dark corners | Coins sombres

static inline float3 tv_sample(texture2d<float> source, float x, float y, float bleedOffset) {
    float3 c = sk_to_linear(source.sample(sk_linear, float2(x, y)).rgb);
    if (bleedOffset > 0.0) {
        const float r = source.sample(sk_linear, float2(x - bleedOffset, y)).r;
        c.r = pow(saturate(r), 2.2);
    }
    return c;
}

static float3 tv_row(texture2d<float> source, float x, float y, float stepX, float bleedOffset) {
    if (stepX <= 0.0) {
        return tv_sample(source, x, y, bleedOffset);
    }
    constexpr float weights[5] = { 0.13533528, 0.60653066, 1.0, 0.60653066, 0.13533528 };
    constexpr float invTotal = 1.0 / (weights[0] + weights[1] + weights[2] + weights[3] + weights[4]);
    float3 sum = float3(0.0);
    for (int k = -2; k <= 2; ++k) {
        sum += tv_sample(source, x + float(k) * stepX, y, bleedOffset) * weights[k + 2];
    }
    return sum * invTotal;
}

fragment float4 sk_fragment(SKVertex in [[stage_in]], texture2d<float> source [[texture(0)]],
                            constant SKUniforms& u [[buffer(4)]]) {
    const float2 px = 1.0 / u.sourceSize;
    const float stepX = u.params[1] * 0.8 * px.x, bleedOffset = u.params[2] * 0.9 * px.x;
    const float y = in.uv.y * u.sourceSize.y - 0.5;
    const float base = floor(y), f = y - base;
    const float3 row0 = tv_row(source, in.uv.x, (base + 0.5) * px.y, stepX, bleedOffset);
    const float3 row1 = tv_row(source, in.uv.x, (base + 1.5) * px.y, stepX, bleedOffset);
    const float strength = u.params[0];
    float3 c = sk_scanlines(row0, row1, f, strength);

    float3 slot = float3(0.7);
    slot[(uint(in.position.x) + (uint(in.position.y) / 3u) % 2u) % 3u] = 1.3;
    c *= mix(float3(1.0), slot, u.params[3]);

    const float2 v = in.uv * (1.0 - in.uv);
    c *= mix(1.0, pow(saturate(16.0 * v.x * v.y), 0.35), u.params[4]);
    return float4(sk_to_display(c * (1.0 + strength * 0.25)), 1.0);
}
