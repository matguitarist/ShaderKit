// @name Rounded pixels | Pixels arrondis
// @summary Rounds the corners of diagonal edges without blurring, with the Scale2x rule. | Arrondit les coins des bords en diagonale sans flou, avec la règle Scale2x.
// @credit Written for ShaderKit (MIT), after the Scale2x/EPX rule (public domain)
// @param tolerance 0 0.3 0.05 | Colour tolerance | Tolérance de couleur

static bool same(float3 a, float3 b, float tolerance) { return distance(a, b) <= tolerance; }

fragment float4 sk_fragment(SKVertex in [[stage_in]], texture2d<float> source [[texture(0)]],
                            constant SKUniforms& u [[buffer(4)]]) {
    const float2 pos = in.uv * u.sourceSize;
    const float2 p = floor(pos), q = fract(pos);
    const float t = u.params[0];
    const float3 P = sk_pixel(source, p);
    const float3 A = sk_pixel(source, p + float2(0, -1)), B = sk_pixel(source, p + float2(1, 0));
    const float3 C = sk_pixel(source, p + float2(-1, 0)), D = sk_pixel(source, p + float2(0, 1));
    float3 c = P;
    if (q.y < 0.5) {
        if (q.x < 0.5) { if (same(C, A, t) && !same(C, D, t) && !same(A, B, t)) c = A; }
        else           { if (same(A, B, t) && !same(A, C, t) && !same(B, D, t)) c = B; }
    } else {
        if (q.x < 0.5) { if (same(D, C, t) && !same(D, B, t) && !same(C, A, t)) c = C; }
        else           { if (same(B, D, t) && !same(B, A, t) && !same(D, C, t)) c = D; }
    }
    return float4(c, 1.0);
}
