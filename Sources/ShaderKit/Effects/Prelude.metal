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

// A scanline's beam: brighter lines are wider. d is the distance from the line's centre in lines.
static inline float sk_beam(float d, float3 color, float strength) {
    const float width = mix(1.2, mix(0.24, 0.5, sqrt(sk_luma(color))), strength);
    return exp(-(d * d) / (2.0 * width * width));
}
