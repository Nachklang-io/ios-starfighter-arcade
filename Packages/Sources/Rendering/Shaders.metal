#include <metal_stdlib>
using namespace metal;

struct GameUniforms {
    float4 destRect;      // x, y, w, h in normalized device coords (y up)
    float2 sourceSize;    // delivered frame, texels
    float2 outputSize;    // destination rect, pixels
    int rotation;         // counter-clockwise quarter turns (libretro SET_ROTATION)
    int filter;           // 0 = nearest, 1 = sharp bilinear
    int crt;              // 0 = off, 1 = on
    float curvature;      // CRT barrel strength, ~0.0 - 0.15
    float scanlineStrength;
    float maskStrength;
};

struct VertexOut {
    float4 position [[position]];
    float2 screenUV;      // 0..1 across the destination rect, origin top-left
};

vertex VertexOut game_vertex(uint vid [[vertex_id]], constant GameUniforms &u [[buffer(0)]]) {
    // Triangle strip: (0,0) (1,0) (0,1) (1,1) in screen UV.
    float2 uv = float2(vid & 1, vid >> 1);
    float2 ndc = float2(u.destRect.x + uv.x * u.destRect.z,
                        u.destRect.y + u.destRect.w - uv.y * u.destRect.w);
    VertexOut out;
    out.position = float4(ndc, 0, 1);
    out.screenUV = uv;
    return out;
}

/// Maps a displayed (rotated) UV back to the delivered frame's UV.
/// Rotating the frame r * 90° counter-clockwise for display means:
///   r=1: src = (1 - v, u)   r=2: src = (1 - u, 1 - v)   r=3: src = (v, 1 - u)
static float2 source_uv(float2 uv, int rotation) {
    switch (rotation & 3) {
        case 1: return float2(1.0 - uv.y, uv.x);
        case 2: return float2(1.0 - uv.x, 1.0 - uv.y);
        case 3: return float2(uv.y, 1.0 - uv.x);
        default: return uv;
    }
}

/// Sharp bilinear: nearest-neighbour inside each texel, linear only across the
/// thin seam between texels, sized so the seam is about one output pixel wide.
static float3 sample_sharp(texture2d<float> tex, sampler linearSampler, float2 uv, float2 texSize, float2 scale) {
    float2 texel = uv * texSize;
    float2 base = floor(texel);
    float2 f = fract(texel) - 0.5;
    float2 range = 0.5 - 0.5 / max(scale, 1.0);
    float2 adjusted = (f - clamp(f, -range, range)) * max(scale, 1.0) + 0.5;
    return tex.sample(linearSampler, (base + adjusted) / texSize).rgb;
}

fragment float4 game_fragment(VertexOut in [[stage_in]],
                              constant GameUniforms &u [[buffer(0)]],
                              texture2d<float> tex [[texture(0)]]) {
    constexpr sampler nearestSampler(filter::nearest, address::clamp_to_edge);
    constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);

    float2 uv = in.screenUV;
    float vignette = 1.0;
    if (u.crt != 0) {
        // Barrel distortion around the centre; pixels pushed outside become black bezel.
        float2 c = uv * 2.0 - 1.0;
        c *= 1.0 + u.curvature * dot(c, c) * float2(0.6, 0.8);
        uv = c * 0.5 + 0.5;
        if (any(uv < 0.0) || any(uv > 1.0)) return float4(0, 0, 0, 1);
        float2 edge = uv * (1.0 - uv);
        vignette = clamp(pow(edge.x * edge.y * 24.0, 0.18), 0.0, 1.0);
    }

    float2 src = source_uv(uv, u.rotation);
    bool swapped = (u.rotation & 1) != 0;
    float2 outInSource = swapped ? u.outputSize.yx : u.outputSize;
    float2 scale = floor(outInSource / u.sourceSize);

    float3 color = u.filter == 1
        ? sample_sharp(tex, linearSampler, src, u.sourceSize, scale)
        : tex.sample(nearestSampler, src).rgb;

    if (u.crt != 0) {
        // Scanlines follow the original raster rows of the delivered frame, so a
        // vertical game shows them vertically, as on its rotated cabinet monitor.
        float row = fract(src.y * u.sourceSize.y);
        float beam = exp(-pow((row - 0.5) * 3.2, 2.0));
        float luma = dot(color, float3(0.299, 0.587, 0.114));
        float scan = mix(1.0, mix(0.55, 1.0, luma) * beam + (1.0 - beam) * 0.35, u.scanlineStrength);
        color *= scan * 1.25;

        // Aperture-grille style RGB triads in output pixel space.
        int phase = int(in.position.x) % 3;
        float3 mask = phase == 0 ? float3(1.0, 0.7, 0.7) : phase == 1 ? float3(0.7, 1.0, 0.7) : float3(0.7, 0.7, 1.0);
        color *= mix(float3(1.0), mask, u.maskStrength);
        color *= vignette;
    }
    return float4(saturate(color), 1.0);
}
