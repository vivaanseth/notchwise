// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Liquid Glass for the island and the lock screen.
//
// Fitted to reference screenshots (island and lock-screen player) against the original wallpaper,
// aligned to 0.997 correlation, by scoring candidate optical models with SSIM on the edge band:
//  * The glass is clear: away from the rim the backdrop shows through unshifted.
//  * Near the rim it magnifies: a pixel at depth u (pt) inside the edge shows the backdrop from a point
//    displaced by  A·(1 − u/W)^k  toward the shape's centre (mostly), blended with the inward edge normal:
//        dir = normalize(b·(−n) + (1 − b)·normalize(C − p))
//    Pulling toward a centre point (not just straight in) is what drags features along the edges and into
//    the corners in the reference. The earlier normal-only model produced mirrored stripes instead.
//  * Tiny colour dispersion, a thin cyan-white rim, and (island) a black fade under the notch.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

inline float sdRoundedBox(float2 p, float2 c, float2 halfSize, float r) {
    float2 q = abs(p - c) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

/// Rounded box whose corners are superellipses (n = 2 is a circle; ~4 matches Apple's continuous corners).
inline float sdSquircleBox(float2 p, float2 c, float2 halfSize, float r, float n) {
    float2 q = abs(p - c) - halfSize + r;
    float2 o = max(q, 0.0);
    float outside = pow(pow(o.x, n) + pow(o.y, n) + 1e-12, 1.0 / n);
    return outside + min(max(q.x, q.y), 0.0) - r;
}

/// Inward lens displacement (pt) at depth u inside the edge. lens = (A, λ, W).
inline float lensDisplacement(float u, float3 lens) {
    return lens.x * exp(-u / max(lens.y, 0.01)) * max(0.0, 1.0 - u / max(lens.z, 0.01));
}

// Rim highlight weighting: two opposing lights like Apple's glass (top-left strong, bottom-right softer).
inline float rimLighting(float2 n) {
    float a = pow(max(dot(n, normalize(float2(-0.62, -0.78))), 0.0), 1.4);
    float b = pow(max(dot(n, normalize(float2(0.62, 0.78))), 0.0), 2.0);
    return 0.28 + 0.72 * a + 0.45 * b;
}

// MARK: - Rounded rectangle glass (SwiftUI layerEffect)
//
// rect    : the glass rect inside the layer (x, y, w, h)
// lens    : (squircle radius, A, W, k)                 — pt
// look    : (chroma, gain, rim strength, rim width)
// extra   : (corner exponent, rim inset, softening radius, normal blend b)
// centre  : (cx, cy) of the lens centre inside the layer
inline float2 lensDirection(float2 pos, float2 nrm, float2 centre, float b) {
    float2 toC = centre - pos;
    float l = length(toC);
    float2 c = l > 1e-3 ? toC / l : -nrm;
    float2 d = b * (-nrm) + (1.0 - b) * c;
    return d / max(length(d), 1e-5);
}

constant half3 kRimTint = half3(0.72h, 0.94h, 1.0h);

[[ stitchable ]] half4 glassRect(float2 pos, SwiftUI::Layer layer, float4 rect, float4 lens, float4 look, float4 extra, float4 centre) {
    float2 c = rect.xy + rect.zw * 0.5;
    float2 hs = rect.zw * 0.5;
    float r = min(lens.x, min(hs.x, hs.y));
    float n = max(extra.x, 2.0);
    float d = sdSquircleBox(pos, c, hs, r, n);
    if (d > 1.0) { return half4(0.0); }

    float e = 0.5;
    float gx = sdSquircleBox(pos + float2(e, 0), c, hs, r, n) - sdSquircleBox(pos - float2(e, 0), c, hs, r, n);
    float gy = sdSquircleBox(pos + float2(0, e), c, hs, r, n) - sdSquircleBox(pos - float2(0, e), c, hs, r, n);
    float2 nrm = normalize(float2(gx, gy) + float2(1e-6, 1e-6));

    float u = max(-d, 0.0);
    float D = lens.y * pow(max(0.0, 1.0 - u / max(lens.z, 0.01)), max(lens.w, 0.1));
    float2 dir = lensDirection(pos, nrm, centre.xy, extra.w);
    float chroma = look.x;
    float sr = extra.z;
    float2 o1 = float2(0.5, 0.86) * sr, o2 = float2(0.86, -0.5) * sr;
    float2 pr = pos + dir * D * (1.0 - chroma), pg = pos + dir * D, pb = pos + dir * D * (1.0 + chroma);
    half3 col;
    col.r = (layer.sample(pr + o1).r + layer.sample(pr - o1).r + layer.sample(pr + o2).r + layer.sample(pr - o2).r) * 0.25h;
    col.g = (layer.sample(pg + o1).g + layer.sample(pg - o1).g + layer.sample(pg + o2).g + layer.sample(pg - o2).g) * 0.25h;
    col.b = (layer.sample(pb + o1).b + layer.sample(pb - o1).b + layer.sample(pb + o2).b + layer.sample(pb - o2).b) * 0.25h;
    col *= half(look.y);
    float rim = look.z * exp(-pow((u - extra.y) / max(look.w, 0.1), 2.0));
    col += kRimTint * half(rim);

    float alpha = clamp(0.5 - d, 0.0, 1.0);
    return half4(clamp(col, 0.0h, 1.0h) * half(alpha), half(alpha));
}

// MARK: - Glyph glass (clock digits, colon spheres)
//
// The same inward lens as the panels, applied to glyph outlines. Depth inside the outline is recovered from
// the blurred height field (h ≈ logistic(1.7·u/σ)).
//
// heights : R = blurred glyph mask (σ = lens.w pt), G = sharp coverage
// geo     : (inner origin x, inner origin y, width, height) of the glyph image inside the layer
// lens    : (A, λ, W, σ)            — pt
// look    : (chroma, gain, rim strength, specular)
// tint    : colour mixed into the refracted backdrop (alpha = amount)
[[ stitchable ]] half4 glassGlyphs(float2 pos, SwiftUI::Layer layer, texture2d<half> heights, float4 geo, float4 lens, float4 look, float4 tint, float4 extra) {
    constexpr sampler s(coord::normalized, address::clamp_to_zero, filter::linear);
    float2 uv = (pos - geo.xy) / geo.zw;
    half4 hm = heights.sample(s, uv);
    float cover = hm.g;
    if (cover < 0.004) { return half4(0.0); }

    float2 px = 1.0 / geo.zw;
    float hx = heights.sample(s, uv + float2(px.x, 0)).r - heights.sample(s, uv - float2(px.x, 0)).r;
    float hy = heights.sample(s, uv + float2(0, px.y)).r - heights.sample(s, uv - float2(0, px.y)).r;
    float2 grad = float2(hx, hy);                       // points inward
    float2 inward = grad / max(length(grad), 1e-5);
    float h = clamp(float(hm.r), 0.02, 0.98);
    float sigma = max(lens.w, 0.5);
    float u = max(0.0, sigma / 1.7 * log(h / (1.0 - h)));   // depth inside the outline (pt)

    float D = lensDisplacement(u, lens.xyz);
    float chroma = look.x;
    float sr = extra.x;                                  // softening radius (pt)
    float2 o1 = float2(0.5, 0.86) * sr, o2 = float2(0.86, -0.5) * sr;
    float2 pr = pos + inward * D * (1.0 + chroma), pg = pos + inward * D, pb = pos + inward * D * (1.0 - chroma);
    half3 col;
    col.r = (layer.sample(pr + o1).r + layer.sample(pr - o1).r + layer.sample(pr + o2).r + layer.sample(pr - o2).r) * 0.25h;
    col.g = (layer.sample(pg + o1).g + layer.sample(pg - o1).g + layer.sample(pg + o2).g + layer.sample(pg - o2).g) * 0.25h;
    col.b = (layer.sample(pb + o1).b + layer.sample(pb - o1).b + layer.sample(pb + o2).b + layer.sample(pb - o2).b) * 0.25h;

    // Milky body: brightened backdrop mixed toward the tint (the reference digits stay light over dark areas).
    col = mix(col * half(look.y), half3(tint.rgb), half(tint.a));

    // Soft pillow bevel: lit from the upper left, shaded lower right, strongest near the outline.
    float3 N = normalize(float3(-hx * 4.0, -hy * 4.0, 1.0));
    float bevel = dot(N.xy, normalize(float2(-0.55, -0.83)));
    col += half3(extra.y * bevel);
    float spec = pow(max(dot(N, normalize(float3(-0.45, -0.75, 0.6))), 0.0), 30.0);
    float edge = 1.0 - smoothstep(0.0, 1.2, abs(u - 0.4));
    col += half3(look.z * edge + look.w * spec);

    return half4(clamp(col, 0.0h, 1.0h) * half(cover), half(cover));
}

// MARK: - Island glass (render pipeline over a live screen capture)
//
// The view covers the island's box. Hanging from the top edge, the body's top
// runs far above the screen so only its lower corners round, and concave ears
// flare into the screen's edge; floating, it is a rounded box of its own.

struct IslandUniforms {
    float4 a; // viewSize.x, viewSize.y, backing scale, opacity
    float4 b; // bodyX, bodyW, bodyBottom, corner radius             (pt)
    float4 c; // ear radius, lens A, lens W, lens k                   (pt)
    float4 d; // view origin on screen (pt, top-left), fadeStart, fadeEnd (pt from the view's top)
    float4 e; // uv = screenPt * e.xy + e.zw
    float4 f; // chroma, gain, fade gamma, rim strength
    float4 g; // rim width, rim inset, corner exponent, normal blend b
    float4 h; // softening radius (pt), overlay-only mode, lens centre y (pt), body top (pt)
    float4 i; // frost mip level deep in the body, body tint
};

struct VOut {
    float4 position [[position]];
};

vertex VOut islandVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    VOut o;
    o.position = float4(p * float2(2, -2) + float2(-1, 1), 0, 1);
    return o;
}

/// Backdrop sample with a 4-tap softening (radius u.h.x pt, wider as it
/// frosts), read from the mip level `lod`: sharp at the rim, a soft wash deep
/// in the body.
inline half3 sampleBackdrop(texture2d<half> bg, constant IslandUniforms& u, float2 pt, float lod) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    float2 uv = (u.d.xy + pt) * u.e.xy + u.e.zw;
    float r = u.h.x + lod * 2.0;
    if (r <= 0.01) { return bg.sample(s, uv, level(lod)).rgb; }
    float2 o1 = float2(0.5, 0.86) * r * u.e.xy, o2 = float2(0.86, -0.5) * r * u.e.xy;
    return (bg.sample(s, uv + o1, level(lod)).rgb + bg.sample(s, uv - o1, level(lod)).rgb
            + bg.sample(s, uv + o2, level(lod)).rgb + bg.sample(s, uv - o2, level(lod)).rgb) * 0.25h;
}

fragment half4 islandFragment(VOut in [[stage_in]], constant IslandUniforms& u [[buffer(0)]], texture2d<half> bg [[texture(0)]]) {
    float2 p = in.position.xy / u.a.z;
    float x0 = u.b.x, w = u.b.y, h = u.b.z, R = u.b.w, t = u.c.x, top = u.h.w;
    float n = max(u.g.z, 2.0);

    float2 c = float2(x0 + w * 0.5, (h + top) * 0.5);
    float2 hs = float2(w * 0.5, (h - top) * 0.5);
    float d = sdSquircleBox(p, c, hs, R, n);
    float bodyCover = clamp(0.5 - d, 0.0, 1.0);

    // Concave ears that flare into the screen's top edge (solid black, like the housing).
    float earCover = 0.0;
    if (t > 0.0 && p.y >= 0.0 && p.y <= t) {
        if (p.x >= x0 - t && p.x <= x0) {
            earCover = clamp(length(p - float2(x0 - t, t)) - t + 0.5, 0.0, 1.0);
        } else if (p.x >= x0 + w && p.x <= x0 + w + t) {
            earCover = clamp(length(p - float2(x0 + w + t, t)) - t + 0.5, 0.0, 1.0);
        }
    }
    float cover = max(bodyCover, earCover);
    if (cover <= 0.0) { return half4(0.0); }

    float e = 0.5;
    float gx = sdSquircleBox(p + float2(e, 0), c, hs, R, n) - sdSquircleBox(p - float2(e, 0), c, hs, R, n);
    float gy = sdSquircleBox(p + float2(0, e), c, hs, R, n) - sdSquircleBox(p - float2(0, e), c, hs, R, n);
    float2 nrm = normalize(float2(gx, gy) + float2(1e-6, 1e-6));

    float depth = max(-d, 0.0);
    // Black under the camera, easing out and in over most of the island, so
    // no line shows where it clears.
    float fadeLinear = clamp((p.y - u.d.z) / max(u.d.w - u.d.z, 1.0), 0.0, 1.0);
    float fadeT = pow(fadeLinear * fadeLinear * (3.0 - 2.0 * fadeLinear), max(u.f.z, 0.05));
    // Softly frosted where the glass bends at its rim, so the bend still
    // shows but an edge behind it turns to a gradient rather than a curved
    // line, and fully frosted deeper in, where the windows behind would
    // otherwise draw their shapes across the island.
    float frost = max(0.45, smoothstep(0.0, max(u.c.z, 1.0), depth));
    float rimV = u.f.w * exp(-pow((depth - u.g.y) / max(u.g.x, 0.1), 2.0));

    if (u.h.y > 0.5) {
        // Over the window server's own backdrop: the black fade and the rim only (premultiplied).
        if (earCover > bodyCover) { return half4(0.0, 0.0, 0.0, half(cover * u.a.w)); }
        float a = clamp(1.0 - fadeT * u.f.y + rimV, 0.0, 1.0) * cover * u.a.w;
        return half4(kRimTint * half(rimV * cover * u.a.w), half(a));
    }

    float D = u.c.y * pow(max(0.0, 1.0 - depth / max(u.c.z, 0.01)), max(u.c.w, 0.1));
    float2 dir = lensDirection(p, nrm, float2(x0 + w * 0.5, u.h.z), u.g.w);
    float chroma = u.f.x;
    half3 col;
    float lod = frost * u.i.x;
    col.r = sampleBackdrop(bg, u, p + dir * D * (1.0 - chroma), lod).r;
    col.g = sampleBackdrop(bg, u, p + dir * D, lod).g;
    col.b = sampleBackdrop(bg, u, p + dir * D * (1.0 + chroma), lod).b;

    // Black from under the camera, clearing toward the lip, a light tint deep
    // in the body so what is on it reads, then the thin cyan-white rim.
    col *= half(u.f.y * fadeT * (1.0 - u.i.y * frost));
    col += kRimTint * half(rimV);

    if (earCover > bodyCover) { col = half3(0.0); }
    float a = cover * u.a.w;
    return half4(clamp(col, 0.0h, 1.0h) * half(a), half(a));
}
