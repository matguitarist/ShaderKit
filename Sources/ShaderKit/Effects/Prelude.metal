// ShaderKit's contract (MIT). An effect's program is this prelude followed by the effect's source.
// The host draws a rectangle with sk_vertex and the effect's sk_fragment, with the picture in
// texture 0 and SKUniforms in fragment buffer 4. Hosts: ShaderKit's EffectRenderer (previews and
// tests) and gbarecomp's metal_effect.mm (Metroid Advance Launcher Plus).
#include <metal_stdlib>
using namespace metal;

struct SKUniforms {
    float2 sourceSize;   // the picture, in pixels (240 x 160 for a Game Boy Advance)
    float2 outputSize;   // the rectangle the effect fills, in screen pixels
    float params[8];     // the effect's parameters, in the order its header lists them
    uint frame;          // frames drawn since the effect loaded
    float time;          // seconds since the effect loaded
};

struct SKVertex {
    float4 position [[position]];
    float2 uv;           // 0,0 at the picture's top left, 1,1 at its bottom right
};

vertex SKVertex sk_vertex(uint id [[vertex_id]]) {
    const float2 corner = float2(float(id & 1u), float(id >> 1));
    SKVertex out;
    out.uv = corner;
    out.position = float4(corner.x * 2.0 - 1.0, 1.0 - corner.y * 2.0, 0.0, 1.0);
    return out;
}

constexpr sampler sk_linear(filter::linear, address::clamp_to_edge);
constexpr sampler sk_nearest(filter::nearest, address::clamp_to_edge);

// The picture's pixel at whole-pixel coordinates, clamped to its edges.
static inline float3 sk_pixel(texture2d<float> source, float2 p) {
    const float2 size = float2(source.get_width(), source.get_height());
    return source.read(uint2(clamp(p, float2(0.0), size - 1.0))).rgb;
}

static inline float3 sk_to_linear(float3 c) { return pow(saturate(c), float3(2.2)); }
static inline float3 sk_to_display(float3 c) { return pow(saturate(c), float3(1.0 / 2.2)); }
static inline float sk_luma(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }

// How much of the stretch from a to b lies between low and high of a cell, cells repeating every 1.
static inline float sk_covered(float a, float b, float low, float high) {
    const float span = high - low;
    const float upToA = floor(a) * span + clamp(fract(a), low, high) - low;
    const float upToB = floor(b) * span + clamp(fract(b), low, high) - low;
    return (upToB - upToA) / (b - a);
}

static inline float3 sk_covered(float a, float b, float3 low, float3 high) {
    const float3 span = high - low;
    const float3 upToA = floor(a) * span + clamp(fract(a), low, high) - low;
    const float3 upToB = floor(b) * span + clamp(fract(b), low, high) - low;
    return (upToB - upToA) / (b - a);
}

// How much of this screen pixel is the gap at the top (y) and left (x) of the picture's pixels: one
// screen pixel wide, faded out below 2x. pos is in picture pixels, scale in screen pixels for each.
static inline float2 sk_gap(float2 pos, float2 scale) {
    const float2 gap = 1.0 / max(scale, float2(1.0));
    const float2 halfPixel = 0.5 / scale;
    const float2 from = pos - halfPixel, to = pos + halfPixel;
    return float2(sk_covered(from.x, to.x, 0.0, gap.x),
                  sk_covered(from.y, to.y, 0.0, gap.y)) * saturate(min(scale.x, scale.y) - 1.0);
}

// A scanline's beam width: brighter lines are wider.
static inline float sk_beam_width(float3 color, float strength) {
    return mix(1.2, mix(0.24, 0.5, sqrt(max(sk_luma(color), 0.0))), strength);
}

// A scanline's beam: brighter lines are wider. d is the distance from the line's centre in lines.
static inline float sk_beam(float d, float3 color, float strength) {
    const float width = sk_beam_width(color, strength);
    return exp(-(d * d) / (2.0 * width * width));
}

// What a line's beam adds up to over the two lines around a point (tanh stands in for erf), so
// dividing by it keeps the picture as bright as it was.
static inline float sk_beam_energy(float3 color, float strength) {
    const float width = sk_beam_width(color, strength);
    return 2.5066 * width * tanh(0.8505 / width);
}

// The light between two lines, f (0 to 1) of the way from row0 to row1, in linear colour.
static inline float3 sk_scanlines(float3 row0, float3 row1, float f, float strength) {
    const float bw0 = sk_beam_width(row0, strength), bw1 = sk_beam_width(row1, strength);
    const float d1 = 1.0 - f;
    const float w0 = exp(-(f * f) / (2.0 * bw0 * bw0));
    const float w1 = exp(-(d1 * d1) / (2.0 * bw1 * bw1));
    const float e0 = 2.5066 * bw0 * tanh(0.8505 / bw0);
    const float e1 = 2.5066 * bw1 * tanh(0.8505 / bw1);
    const float3 lit = row0 * (w0 / e0) + row1 * (w1 / e1);
    return mix((row0 * w0 + row1 * w1) / max(w0 + w1, 1e-4), lit, strength);
}
