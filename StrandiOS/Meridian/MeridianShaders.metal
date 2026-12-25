#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float meridian_hash(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031f);
    q += dot(q, q.yzx + 33.33f);
    return fract((q.x + q.y) * q.z);
}

static float meridian_noise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * f * (f * (f * 6.0f - 15.0f) + 10.0f);
    return mix(
        mix(meridian_hash(i), meridian_hash(i + float2(1.0f, 0.0f)), f.x),
        mix(meridian_hash(i + float2(0.0f, 1.0f)), meridian_hash(i + float2(1.0f, 1.0f)), f.x),
        f.y
    );
}

static float meridian_side(float d, float inset, float blur) {
    float x = max((d - inset) / max(blur, 0.001f) + 0.35f, 0.0f);
    return 1.0f - exp(-pow(x, 1.6f));
}

/// Native Apple Metal port of Meridian's `assets/aura/aura.sksl`.
/// Renders a dark matte core over a slowly drifting rim colour field, glowing halo,
/// subtle static grain, and a top-left glass specular lip.
[[ stitchable ]] half4 auraSurface(
    float2 position,
    half4 currentColor,
    float2 size,
    float radius,
    float time,
    float2 tilt,
    float4 inset,
    float blur,
    float flow,
    half4 coreCol,
    half4 deepCol,
    half4 midCol,
    half4 rimCol,
    half4 rim2Col,
    half4 blobCol,
    float4 blobAt,
    float halo
) {
    float m = max(min(size.x, size.y), 1.0f);
    float2 uv = position / max(size, float2(1.0f));
    float2 pm = position / m;

    float t = time * 2.8f;
    float2 w = float2(0.0f);
    if (flow > 0.0f) {
        w = float2(
            meridian_noise(pm * 1.7f + float2(t * 0.21f, -t * 0.13f))
                + 0.5f * meridian_noise(pm * 3.1f + float2(-t * 0.17f, t * 0.23f) + 9.0f),
            meridian_noise(pm * 1.7f + float2(-t * 0.16f, t * 0.19f) + 21.0f)
                + 0.5f * meridian_noise(pm * 3.1f + float2(t * 0.14f, t * 0.2f) + 37.0f)
        ) - 0.75f;
    }

    float2 orbit = float2(cos(t * 0.42f), sin(t * 0.33f)) * 0.85f;
    float2 q = pm + (w * 1.7f + orbit) * flow - tilt * 0.05f;
    float2 s = size / m;

    float swell = 0.034f * sin(t * 0.5f) * step(0.0001f, flow);
    float4 ins = inset + swell;
    float core = meridian_side(q.x, ins.x, blur)
               * meridian_side(q.y, ins.y, blur)
               * meridian_side(s.x - q.x, ins.z, blur)
               * meridian_side(s.y - q.y, ins.w, blur);
    float f = 1.0f - core;

    float hue = clamp(meridian_noise(uv * 1.6f + float2(t * 0.17f, -t * 0.14f) + 4.0f) * 1.9f - 0.45f, 0.0f, 1.0f);
    float3 uCore = float3(coreCol.rgb);
    float3 uDeep = float3(deepCol.rgb);
    float3 uMid = float3(midCol.rgb);
    float3 uRim = mix(float3(rimCol.rgb), float3(rim2Col.rgb), hue);

    float3 col = mix(uCore, uDeep, smoothstep(0.0f, 0.42f, f));
    col = mix(col, uMid, smoothstep(0.28f, 0.74f, f));
    col = mix(col, uRim, smoothstep(0.62f, 1.0f, f));

    if (blobAt.w > 0.001f) {
        float2 bc = blobAt.xy + (w.yx * 1.6f + orbit.yx) * flow - tilt * 0.03f;
        float2 bd = (uv - bc) * s / max(blobAt.z, 0.001f);
        col = mix(col, float3(blobCol.rgb), exp(-dot(bd, bd) * 1.6f) * blobAt.w);
    }

    float2 h = size * 0.5f;
    float2 c = position - h;
    float2 k = abs(c) - h + radius;
    float2 kp = max(k, 0.0f);
    float len = pow(pow(kp.x, 2.6f) + pow(kp.y, 2.6f), 1.0f / 2.6f);
    float d = min(max(k.x, k.y), 0.0f) + len - radius;

    col = mix(col, uRim, halo * exp(d / (0.028f * m)));

    float g = meridian_hash(floor(position * 0.5f) + 0.5f) - 0.5f;
    col += g * (0.006f + 0.045f * dot(col, float3(0.3f, 0.5f, 0.2f)));

    float2 n = (len > 0.001f)
        ? normalize(kp * sign(c))
        : (k.x > k.y ? float2(sign(c.x), 0.0f) : float2(0.0f, sign(c.y)));
    float2 l = normalize(float2(-0.55f, -0.84f) + tilt * 0.9f);
    float lit = pow(max(dot(n, l), 0.0f), 2.0f) + 0.28f * pow(max(dot(n, -l), 0.0f), 3.0f);
    float lip = 1.0f - smoothstep(0.0f, 2.4f, abs(d + 1.2f));
    col += lip * (0.12f + lit) * 0.16f;

    return half4(half3(clamp(col, 0.0f, 1.0f)), currentColor.a);
}

static float flow_noise(float2 p) {
    return meridian_noise(p) * 2.0f - 1.0f;
}

static float flow_height(float2 p, float t) {
    float a = flow_noise(p * 0.9f + float2(t * 0.16f, -t * 0.11f));
    return a + 0.45f * flow_noise(p * 1.7f + a * 0.6f + float2(-t * 0.13f, t * 0.17f) + 11.0f);
}

/// Native Apple Metal port of Meridian's `assets/aura/flow.sksl`.
[[ stitchable ]] half4 flowSurface(
    float2 position,
    half4 currentColor,
    float2 size,
    float time,
    float2 tilt,
    half4 colA,
    half4 colB,
    half4 colC,
    half4 colBase,
    float4 orb,
    float2 fade
) {
    float m = max(min(size.x, size.y), 1.0f);
    float2 uv = position / max(size, float2(1.0f));
    float2 p = (position - size * 0.5f) / m * 2.0f - tilt * 0.12f;
    float t = time * 2.6f;

    p += float2(sin(t * 0.21f), cos(t * 0.17f)) * 0.45f;
    float turn = 0.5f * sin(t * 0.09f);
    p = float2(p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn));

    float h = flow_height(p, t);
    float e = 0.04f;
    float3 n = normalize(float3(
        h - flow_height(p + float2(e, 0.0f), t),
        h - flow_height(p + float2(0.0f, e), t),
        e * 1.6f
    ));
    float3 col = mix(float3(colA.rgb), float3(colC.rgb), smoothstep(-0.9f, 0.9f, p.x * 0.7f + p.y * 0.35f + h * 0.8f));
    col = mix(col, float3(colB.rgb), smoothstep(0.35f, 0.98f, n.z));
    float lit = dot(n, normalize(float3(-0.5f + tilt.x, -0.7f + tilt.y, 0.6f)));
    col *= 0.62f + 0.55f * max(lit, 0.0f);

    float vis = 1.0f;
    if (orb.z > 0.0f) {
        float2 d = (position - orb.xy * size) / m;
        float wob = 0.05f * flow_noise(normalize(d + 0.0001f) * 1.3f + t * 0.35f);
        vis = 1.0f - smoothstep(orb.z * (1.0f - orb.w), orb.z * (1.0f + orb.w), length(d) + wob * orb.z);
    }
    vis *= 1.0f - smoothstep(fade.x, fade.y, uv.y);
    col = mix(float3(colBase.rgb), col, vis);
    col += (meridian_hash(floor(position * 0.5f) + 0.5f) - 0.5f) * (0.006f + 0.04f * dot(col, float3(0.3f, 0.5f, 0.2f)));

    return half4(half3(clamp(col, 0.0f, 1.0f)), currentColor.a);
}

/// Interactive Zen Space fluid shader: advects luminous magenta, indigo, cyan, amber,
/// and lime silk plumes around up to 6 active touch trails (xy = normalized pos, z = age, w = energy).
[[ stitchable ]] half4 zenFluidSurface(
    float2 position,
    half4 currentColor,
    float2 size,
    float time,
    float4 t0,
    float4 t1,
    float4 t2,
    float4 t3,
    float4 t4,
    float4 t5
) {
    float m = max(min(size.x, size.y), 1.0f);
    float2 uv = position / max(size, float2(1.0f));
    float2 p = (position - size * 0.5f) / m * 1.8f;

    // Gentle ambient silk swirl at rest
    float2 swirl = float2(
        flow_noise(p * 1.2f + float2(time * 0.18f, -time * 0.14f)),
        flow_noise(p * 1.2f + float2(-time * 0.15f, time * 0.21f) + 17.0f)
    );
    float2 q = p + swirl * 0.35f;

    float4 trails[6] = { t0, t1, t2, t3, t4, t5 };
    float3 palette[6] = {
        float3(0.86f, 0.24f, 0.58f), // Magenta
        float3(0.24f, 0.52f, 0.96f), // Azure
        float3(0.95f, 0.54f, 0.28f), // Ember
        float3(0.32f, 0.82f, 0.68f), // Mint
        float3(0.58f, 0.34f, 0.92f), // Orchid
        float3(0.85f, 0.94f, 0.29f)  // Meridian Lime
    };

    float3 col = float3(0.02f, 0.015f, 0.045f);
    float baseField = 0.5f + 0.5f * sin(q.x * 2.2f + time * 0.4f) * cos(q.y * 2.0f - time * 0.3f);
    col += mix(float3(0.08f, 0.03f, 0.14f), float3(0.04f, 0.09f, 0.20f), baseField) * 0.85f;

    for (int i = 0; i < 6; i++) {
        float4 tr = trails[i];
        if (tr.w <= 0.005f) continue;
        float2 c = (tr.xy * size - size * 0.5f) / m * 1.8f;
        float2 d = q - c;
        float angle = tr.w * 2.4f / (dot(d, d) + 0.18f);
        float cs = cos(angle);
        float sn = sin(angle);
        float2 rd = float2(d.x * cs - d.y * sn, d.x * sn + d.y * cs);
        float spread = 0.14f + tr.z * 0.26f;
        float plume = exp(-dot(rd, rd) / max(spread, 0.02f)) * tr.w;
        float ring = exp(-pow(length(d) - (0.12f + tr.z * 0.35f), 2.0f) * 26.0f) * tr.w * 0.45f;
        col += palette[i] * (plume * 1.15f + ring);
    }

    // Subtle filmic tone curve + anti-banding grain
    col = col / (1.0f + col * 0.55f);
    col += (meridian_hash(floor(position * 0.5f) + 0.5f) - 0.5f) * 0.012f;
    return half4(half3(clamp(col, 0.0f, 1.0f)), 1.0h);
}
