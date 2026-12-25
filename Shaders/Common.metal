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
    float4 row0; // resolution.xy, time, sceneIndex
    float4 row1; // cameraSpeed, warp, pulsate, glow
    float4 row2; // fold, tubeRadius, twist, power
    float4 row3; // ifsMode, audioSub, audioBass, audioMid
    float4 row4; // audioHigh, audioAir, onset, palCycle
    float4 row5; // palPhase, palFreq, saturation, contrast
    float4 row6; // gamma, audioColorShift, modWarp, modCamera
    float4 row7; // modPulse, modPalette, modGlow, cameraPhase
    float4 row8; // palettePhase, crossfade, outgoingScene, pad
    float4 row9; // drumPulse, waveAge0, waveAge1, waveAge2
    float4 row10; // ferrofluidSpikePulse, ferrofluidCorePulse, pad, pad
    float4 row11; // spectrum 0-3
    float4 row12; // spectrum 4-7
    float4 row13; // spectrum 8-11
    float4 row14; // spectrum 12-15
};

struct PostUniforms {
    float4 row0; // resolution.xy, time, feedback
    float4 row1; // feedbackZoom, feedbackRotate, chromatic, scanlines
    float4 row2; // curvature, vignette, vhsTear, tracking
    float4 row3; // blockDisplace, datamosh, bitCrush, dither
    float4 row4; // grain, bloom, onset, audioBass
    float4 row5; // audioAir, glitchTrigger, pad, pad
};

static inline float2 uResolution(constant SceneUniforms &u) { return u.row0.xy; }
static inline float uTime(constant SceneUniforms &u) { return u.row0.z; }
static inline float uSceneIndex(constant SceneUniforms &u) { return u.row0.w; }
static inline float uCameraPhase(constant SceneUniforms &u) { return u.row7.w; }
static inline float uPalettePhase(constant SceneUniforms &u) { return u.row8.x; }
static inline float uCrossfade(constant SceneUniforms &u) { return u.row8.y; }
static inline float uOutgoingScene(constant SceneUniforms &u) { return u.row8.z; }
static inline float uDrumPulse(constant SceneUniforms &u) { return u.row9.x; }
static inline float uWaveAge0(constant SceneUniforms &u) { return u.row9.y; }
static inline float uWaveAge1(constant SceneUniforms &u) { return u.row9.z; }
static inline float uWaveAge2(constant SceneUniforms &u) { return u.row9.w; }
static inline float uCameraSpeed(constant SceneUniforms &u) { return u.row1.x; }
static inline float uWarp(constant SceneUniforms &u) {
    float w = u.row1.y;
    if (!isfinite(w)) return 0.65;
    if (w >= 0.0 && w <= 1.0) return w;
    // Additive drift can leave the slider range; fold smoothly so mix factors stay valid.
    return 0.5 - 0.5 * cos(w * 3.14159265);
}
static inline float uPulsate(constant SceneUniforms &u) { return u.row1.z; }
static inline float uGlow(constant SceneUniforms &u) { return u.row1.w; }
static inline float uFold(constant SceneUniforms &u) { return u.row2.x; }
static inline float uTubeRadius(constant SceneUniforms &u) { return u.row2.y; }
static inline float uTwist(constant SceneUniforms &u) {
    float t = u.row2.z;
    return isfinite(t) ? t : 0.5;
}
static inline float uPower(constant SceneUniforms &u) {
    float p = u.row2.w;
    if (!isfinite(p)) return 8.0;
    return clamp(p, 4.0, 12.0);
}
static inline float uIfsMode(constant SceneUniforms &u) { return u.row3.x; }
static inline float uAudioSub(constant SceneUniforms &u) { return u.row3.y; }
static inline float uAudioBass(constant SceneUniforms &u) { return u.row3.z; }
static inline float uAudioMid(constant SceneUniforms &u) { return u.row3.w; }
static inline float uAudioHigh(constant SceneUniforms &u) { return u.row4.x; }
static inline float uAudioAir(constant SceneUniforms &u) { return u.row4.y; }
static inline float uOnset(constant SceneUniforms &u) { return u.row4.z; }
static inline float uPalCycle(constant SceneUniforms &u) { return u.row4.w; }
static inline float uPalPhase(constant SceneUniforms &u) {
    float p = u.row5.x;
    return isfinite(p) ? p : 0.0;
}
static inline float uPalFreq(constant SceneUniforms &u) { return u.row5.y; }
static inline float uSaturation(constant SceneUniforms &u) { return u.row5.z; }
static inline float uContrast(constant SceneUniforms &u) { return u.row5.w; }
static inline float uGamma(constant SceneUniforms &u) { return u.row6.x; }
static inline float uAudioColorShift(constant SceneUniforms &u) { return u.row6.y; }
static inline float uModWarp(constant SceneUniforms &u) { return u.row6.z; }
static inline float uModCamera(constant SceneUniforms &u) { return u.row6.w; }
static inline float uModPulse(constant SceneUniforms &u) { return u.row7.x; }
static inline float uModPalette(constant SceneUniforms &u) { return u.row7.y; }
static inline float uModGlow(constant SceneUniforms &u) { return u.row7.z; }
static inline float uFerroSpikes(constant SceneUniforms &u) {
    float v = u.row10.x;
    return isfinite(v) ? clamp(v, 0.0, 1.0) : 0.55;
}
static inline float uFerroCore(constant SceneUniforms &u) {
    float v = u.row10.y;
    return isfinite(v) ? clamp(v, 0.0, 1.0) : 0.50;
}
static inline float uSpectrum(constant SceneUniforms &u, int index) {
    int i = clamp(index, 0, 15);
    float4 row = u.row11;
    if (i >= 12) row = u.row14;
    else if (i >= 8) row = u.row13;
    else if (i >= 4) row = u.row12;
    float v = row[i & 3];
    return isfinite(v) ? clamp(v, 0.0, 1.0) : 0.0;
}

static inline float2 pResolution(constant PostUniforms &u) { return u.row0.xy; }
static inline float pTime(constant PostUniforms &u) { return u.row0.z; }
static inline float pFeedback(constant PostUniforms &u) { return u.row0.w; }
static inline float pFeedbackZoom(constant PostUniforms &u) { return u.row1.x; }
static inline float pFeedbackRotate(constant PostUniforms &u) { return u.row1.y; }
static inline float pChromatic(constant PostUniforms &u) { return u.row1.z; }
static inline float pScanlines(constant PostUniforms &u) { return u.row1.w; }
static inline float pCurvature(constant PostUniforms &u) { return u.row2.x; }
static inline float pVignette(constant PostUniforms &u) { return u.row2.y; }
static inline float pVhsTear(constant PostUniforms &u) { return u.row2.z; }
static inline float pTracking(constant PostUniforms &u) { return u.row2.w; }
static inline float pBlockDisplace(constant PostUniforms &u) { return u.row3.x; }
static inline float pDatamosh(constant PostUniforms &u) { return u.row3.y; }
static inline float pBitCrush(constant PostUniforms &u) { return u.row3.z; }
static inline float pDither(constant PostUniforms &u) { return u.row3.w; }
static inline float pGrain(constant PostUniforms &u) { return u.row4.x; }
static inline float pBloom(constant PostUniforms &u) { return u.row4.y; }
static inline float pOnset(constant PostUniforms &u) { return u.row4.z; }
static inline float pAudioBass(constant PostUniforms &u) { return u.row4.w; }
static inline float pAudioAir(constant PostUniforms &u) { return u.row5.x; }
static inline float pGlitchTrigger(constant PostUniforms &u) { return u.row5.y; }

static inline float hash11(float n) {
    return fract(sin(n) * 43758.5453123);
}

static inline float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453123);
}

static inline float2 hash22(float2 p) {
    return float2(hash21(p), hash21(p + float2(19.17, 7.31)));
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
    float energy = (uAudioBass(u) + uAudioMid(u) + uOnset(u)) / 3.0;
    float phase = uPalPhase(u) + uPalettePhase(u) + energy * uAudioColorShift(u) * uModPalette(u);
    float tt = t * max(uPalFreq(u), 0.05) + phase;
    float3 col = a + b * cos(6.2831853 * (c * tt + d));
    float sat = uSaturation(u);
    if (sat <= 0.001 && length(a) + length(b) < 0.001) {
        // Guard against an unbound/zeroed uniform buffer producing a black frame.
        a = float3(0.50, 0.50, 0.55);
        b = float3(0.50, 0.45, 0.50);
        c = float3(1.00, 1.00, 0.50);
        d = float3(0.80, 0.90, 0.30);
        col = a + b * cos(6.2831853 * (c * tt + d));
        sat = 1.0;
    }
    float l = dot(col, float3(0.2126, 0.7152, 0.0722));
    col = mix(float3(l), col, max(sat, 0.0));
    col = (col - 0.5) * max(uContrast(u), 0.05) + 0.5;
    col = pow(max(col, float3(1e-5)), float3(1.0 / max(uGamma(u), 0.05)));
    col = select(float3(0.0), col, isfinite(col));
    return clamp(col, 0.0, 1.0);
}

static inline float3 sanitizeRGB(float3 col) {
    col = select(float3(0.0), col, isfinite(col));
    return col;
}

static inline float sdTorus(float3 p, float2 t) {
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

static inline float sdSphere(float3 p, float r) {
    return length(p) - r;
}

static inline float3 acesToneMap(float3 x) {
    x = max(x, float3(0.0));
    float3 mapped = (x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14);
    return clamp(mapped, 0.0, 1.0);
}

static inline float sdCapsule(float3 p, float3 a, float3 b, float r) {
    float3 pa = p - a;
    float3 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

static inline float sdRoundCone(float3 p, float3 a, float3 b, float r1, float r2) {
    float3 ba = b - a;
    float l2 = dot(ba, ba);
    float rr = r1 - r2;
    float a2 = l2 - rr * rr;
    float il2 = 1.0 / max(l2, 1e-5);
    float3 pa = p - a;
    float y = dot(pa, ba);
    float z = y - l2;
    float3 x = pa * l2 - ba * y;
    float x2 = dot(x, x);
    float y2 = y * y * l2;
    float z2 = z * z * l2;
    float k = sign(rr) * rr * rr * x2;
    if (sign(z) * a2 * z2 > k) return sqrt(max(x2 + z2, 0.0)) * il2 - r2;
    if (sign(y) * a2 * y2 < k) return sqrt(max(x2 + y2, 0.0)) * il2 - r1;
    return (sqrt(max(x2 * a2 * il2, 0.0)) + y * rr) * il2 - r1;
}

static inline float sdTaperedCapsule(float3 p, float3 a, float3 b, float r1, float r2) {
    float3 pa = p - a;
    float3 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
    float r = mix(r1, r2, h);
    return length(pa - ba * h) - r;
}

static inline float3 safeNormalize(float3 v, float3 fallback) {
    float len = length(v);
    return len > 1e-5 ? v / len : fallback;
}

static inline float sdConeY(float3 p, float radius, float height) {
    // IQ cone: base at y=0, tip at y=height.
    float2 c = safeNormalize(float3(radius, height, 0.0), float3(0.0, 1.0, 0.0)).xy;
    float2 q = height * float2(c.x / max(c.y, 1e-4), -1.0);
    float2 w = float2(length(p.xz), p.y);
    float2 a = w - q * clamp(dot(w, q) / max(dot(q, q), 1e-5), 0.0, 1.0);
    float2 b = w - q * float2(clamp(w.x / max(q.x, 1e-4), 0.0, 1.0), 1.0);
    float k = sign(q.y);
    float d = min(dot(a, a), dot(b, b));
    float s = max(k * (w.x * q.y - w.y * q.x), k * (w.y - q.y));
    return sqrt(max(d, 0.0)) * sign(s);
}

static inline float3 cameraRay(float2 uv, float3 ro, float3 ta, float fov) {
    float3 fwd = ta - ro;
    float3 ww = length(fwd) > 1e-5 ? normalize(fwd) : float3(0.0, 0.0, 1.0);
    float3 up = abs(ww.y) > 0.95 ? float3(0.0, 0.0, 1.0) : float3(0.0, 1.0, 0.0);
    float3 uu = cross(ww, up);
    uu = length(uu) > 1e-5 ? normalize(uu) : float3(1.0, 0.0, 0.0);
    float3 vv = cross(uu, ww);
    float3 rd = uv.x * uu + uv.y * vv + fov * ww;
    return length(rd) > 1e-5 ? normalize(rd) : ww;
}
