#pragma once

#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

struct SceneUniforms {
    float4 palA;
    float4 palB;
    float4 palC;
    float4 palD;
    float2 resolution;
    float time;
    float sceneIndex;
    float cameraSpeed;
    float warp;
    float pulsate;
    float glow;
    float fold;
    float tubeRadius;
    float twist;
    float power;
    float ifsMode;
    float audioSub;
    float audioBass;
    float audioMid;
    float audioHigh;
    float audioAir;
    float onset;
    float palCycle;
    float palPhase;
    float palFreq;
    float saturation;
    float contrast;
    float gamma;
    float audioColorShift;
    float modWarp;
    float modCamera;
    float modPulse;
    float modPalette;
    float modGlow;
    float pad0;
    float pad1;
    float pad2;
};

struct PostUniforms {
    float2 resolution;
    float time;
    float feedback;
    float feedbackZoom;
    float feedbackRotate;
    float chromatic;
    float scanlines;
    float curvature;
    float vignette;
    float vhsTear;
    float tracking;
    float blockDisplace;
    float datamosh;
    float bitCrush;
    float dither;
    float grain;
    float bloom;
    float onset;
    float audioBass;
    float audioAir;
    float glitchTrigger;
    float pad0;
    float pad1;
};

static inline float hash11(float n) {
    return fract(sin(n) * 43758.5453123);
}

static inline float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453123);
}

static inline float hash31(float3 p) {
    return fract(sin(dot(p, float3(127.1, 311.7, 74.7))) * 43758.5453123);
}

static inline float3 hash33(float3 p) {
    p = float3(dot(p, float3(127.1, 311.7, 74.7)),
               dot(p, float3(269.5, 183.3, 246.1)),
               dot(p, float3(113.5, 271.9, 124.6)));
    return fract(sin(p) * 43758.5453123);
}

static inline float noise(float3 p) {
    float3 i = floor(p);
    float3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float n000 = hash31(i + float3(0, 0, 0));
    float n100 = hash31(i + float3(1, 0, 0));
    float n010 = hash31(i + float3(0, 1, 0));
    float n110 = hash31(i + float3(1, 1, 0));
    float n001 = hash31(i + float3(0, 0, 1));
    float n101 = hash31(i + float3(1, 0, 1));
    float n011 = hash31(i + float3(0, 1, 1));
    float n111 = hash31(i + float3(1, 1, 1));
    float nx00 = mix(n000, n100, f.x);
    float nx10 = mix(n010, n110, f.x);
    float nx01 = mix(n001, n101, f.x);
    float nx11 = mix(n011, n111, f.x);
    float nxy0 = mix(nx00, nx10, f.y);
    float nxy1 = mix(nx01, nx11, f.y);
    return mix(nxy0, nxy1, f.z);
}

static inline float fbm(float3 p) {
    float a = 0.5;
    float s = 0.0;
    for (int i = 0; i < 5; i++) {
        s += a * noise(p);
        p = p * 2.03 + 17.1;
        a *= 0.5;
    }
    return s;
}

static inline float2 rot(float2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

static inline float3 pal(float t, constant SceneUniforms &u) {
    float3 a = u.palA.xyz;
    float3 b = u.palB.xyz;
    float3 c = u.palC.xyz;
    float3 d = u.palD.xyz;
    float energy = (u.audioBass + u.audioMid + u.onset) / 3.0;
    float phase = u.palPhase + u.time * u.palCycle + energy * u.audioColorShift * u.modPalette;
    float tt = t * u.palFreq + phase;
    float3 col = a + b * cos(6.2831853 * (c * tt + d));
    float l = dot(col, float3(0.2126, 0.7152, 0.0722));
    col = mix(float3(l), col, u.saturation);
    col = (col - 0.5) * u.contrast + 0.5;
    col = pow(max(col, 0.0), float3(1.0 / max(u.gamma, 0.05)));
    return clamp(col, 0.0, 1.0);
}

static inline float sdTorus(float3 p, float2 t) {
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

static inline float sdSphere(float3 p, float r) {
    return length(p) - r;
}

static inline float sdCapsule(float3 p, float3 a, float3 b, float r) {
    float3 pa = p - a;
    float3 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

static inline float3 cameraRay(float2 uv, float3 ro, float3 ta, float fov) {
    float3 ww = normalize(ta - ro);
    float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
    float3 vv = cross(uu, ww);
    return normalize(uv.x * uu + uv.y * vv + fov * ww);
}
