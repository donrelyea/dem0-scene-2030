#include "Common.metal"

vertex VertexOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 pos[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    VertexOut out;
    out.position = float4(pos[vid], 0.0, 1.0);
    out.uv = pos[vid] * 0.5 + 0.5;
    return out;
}

// MARK: - Hilbert Torus

float hilbertTorusDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float bass = uAudioBass(u) * uModPulse(u);
    float twistAmt = uTwist(u) + uAudioMid(u) * 0.25;
    float radius = mix(0.16, 0.34, uTubeRadius(u)) * (1.0 + 0.22 * bass + 0.08 * uOnset(u));
    int iters = 4 + int(clamp(uFold(u) * 2.0 + uAudioHigh(u) * uModWarp(u), 0.0, 2.0));

    float3 q = p;
    q.xz = rot(q.xz, uCameraPhase(u) * 0.11);
    q.xy = rot(q.xy, 0.15 * sin(uTime(u) * 0.4));
    trap = 1e5;

    float scale = 1.0;
    for (int i = 0; i < 6; i++) {
        if (i >= iters) break;
        q = abs(q);
        if (q.x < q.y) q.xy = q.yx;
        if (q.x < q.z) q.xz = q.zx;
        q.xy = rot(q.xy, 0.62 + twistAmt * 0.35 + 0.11 * float(i));
        q.yz = rot(q.yz, 0.41 + uWarp(u) * 0.35 * uModWarp(u));
        q -= float3(0.72, 0.48, 0.72) * (1.0 + 0.06 * sin(uTime(u) * 0.5 + float(i)) + 0.05 * bass);
        q *= 1.22;
        scale *= 1.22;
        trap = min(trap, length(q) / scale);
    }
    q /= max(scale, 1e-4);

    float torusR = 1.05 + 0.06 * sin(uTime(u) * 0.35) + 0.10 * uAudioSub(u);
    float d1 = sdTorus(q, float2(torusR, radius));
    float3 q2 = q;
    q2.xy = rot(q2.xy, 1.5707963);
    float d2 = sdTorus(q2, float2(torusR * 0.58, radius * 0.70));
    float d3 = sdTorus(q.yzx, float2(torusR * 0.34, radius * 0.48));
    float d = min(d1, min(d2, d3));
    float inner = sdTorus(q * 1.55, float2(torusR * 0.82, radius * 0.32)) / 1.55;
    d = min(d, inner);
    // Keep a valid bound outside the folded volume.
    float bound = length(p) - 2.6;
    return max(d, bound * 0.15);
}

float3 tetraNormalHilbert(float3 p, constant SceneUniforms &u) {
    float e = 0.0025;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * hilbertTorusDE(p + k.xyy * e, u, dummy) +
        k.yyx * hilbertTorusDE(p + k.yyx * e, u, dummy) +
        k.yxy * hilbertTorusDE(p + k.yxy * e, u, dummy) +
        k.xxx * hilbertTorusDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderHilbert(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.05;
    float trap = 0.0;
    float glowAcc = 0.0;
    float hitTrap = 0.0;
    bool hit = false;
    float3 p = ro;
    for (int i = 0; i < 64; i++) {
        p = ro + rd * t;
        float d = hilbertTorusDE(p, u, trap);
        glowAcc += exp(-14.0 * abs(d)) * (0.014 + 0.02 * uGlow(u));
        if (d < 0.0015 * (1.0 + t * 0.4)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.78, 0.006, 0.35);
        if (t > 14.0) break;
    }
    float3 col = pal(0.08, u) * 0.06;
    if (hit) {
        float3 n = tetraNormalHilbert(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.4, 0.8, -0.3), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float fres = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.4);
        float3 base = pal(hitTrap * 0.35 + t * 0.05, u);
        col = base * (0.22 + 0.78 * ndl) + pal(hitTrap * 0.3 + 0.45, u) * fres * 0.85;
        col += pal(0.7, u) * uGlow(u) * uModGlow(u) * (0.28 + uAudioBass(u));
    }
    col += pal(t * 0.08 + 0.2, u) * glowAcc * (0.7 + uGlow(u));
    float fog = 1.0 - exp(-0.055 * t);
    col = mix(col, pal(0.12, u) * 0.10, fog);
    return col;
}

// MARK: - Organic L-System

float lsystemDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float sway = sin(uTime(u) * 0.7) * 0.12 * (0.4 + uAudioMid(u));
    float breath = 1.0 + 0.10 * uAudioBass(u) * uModPulse(u) + 0.04 * sin(uTime(u) * 1.3);
    p.x += sway;
    p.y += 0.15;
    p /= max(breath, 0.2);

    float bound = length(p) - 2.4;
    if (bound > 0.35) {
        trap = bound;
        return bound;
    }

    trap = 1e5;
    float scale = 1.0;
    int folds = 5 + int(clamp(uFold(u) * 2.0, 0.0, 2.0));
    for (int i = 0; i < 7; i++) {
        if (i >= folds) break;
        p = abs(p);
        if (p.x < p.z) p.xz = p.zx;
        p.xy = rot(p.xy, 0.52 + uTwist(u) * 0.25 + 0.04 * sin(uTime(u) + float(i)));
        p.xz = rot(p.xz, 0.33 + 0.08 * uAudioHigh(u));
        float3 offset = float3(0.28, 0.78, 0.18) * (1.0 + 0.07 * uAudioBass(u) * uModPulse(u));
        p -= offset;
        p *= 1.32;
        scale *= 1.32;
        trap = min(trap, length(p) / scale);
    }
    float tube = (length(p.xz) - mix(0.07, 0.13, uTubeRadius(u))) / max(scale, 1e-4);
    float tip = (length(p) - 0.16) / max(scale, 1e-4);
    return min(tube, tip) * breath;
}

float3 tetraNormalLSystem(float3 p, constant SceneUniforms &u) {
    float e = 0.003;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * lsystemDE(p + k.xyy * e, u, dummy) +
        k.yyx * lsystemDE(p + k.yyx * e, u, dummy) +
        k.yxy * lsystemDE(p + k.yxy * e, u, dummy) +
        k.xxx * lsystemDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderLSystem(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.04;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 56; i++) {
        p = ro + rd * t;
        float d = lsystemDE(p, u, trap);
        glowAcc += exp(-9.0 * max(d, 0.0)) * 0.018;
        if (d < 0.0015 * (1.0 + t * 0.4)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.72, 0.008, 0.32);
        if (t > 12.0) break;
    }
    float3 col = pal(0.05, u) * 0.07;
    if (hit) {
        float3 n = tetraNormalLSystem(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(-0.3, 0.7, 0.4), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float sss = pow(clamp(dot(n, -rd) * 0.5 + 0.5, 0.0, 1.0), 2.0);
        float3 base = pal(hitTrap * 0.55 + p.y * 0.08, u);
        col = base * (0.24 + 0.76 * ndl) + pal(0.6, u) * sss * (0.35 + uGlow(u));
        col += pal(0.85, u) * uAudioBass(u) * uModGlow(u) * 0.30;
    }
    col += pal(0.45 + t * 0.03, u) * glowAcc * (0.75 + uGlow(u) * uModGlow(u));
    col = mix(col, pal(0.1, u) * 0.08, 1.0 - exp(-0.07 * t));
    return col;
}

// MARK: - Mandelbulb

float mandelbulbDE(float3 pos, float power, thread float &trap) {
    float3 z = pos;
    float dr = 1.0;
    float r = 0.0;
    trap = 1e5;
    for (int i = 0; i < 12; i++) {
        r = length(z);
        if (r > 2.0) break;
        trap = min(trap, r);
        float theta = acos(clamp(z.z / max(r, 1e-5), -1.0, 1.0));
        float phi = atan2(z.y, z.x);
        float rr = max(r, 1e-5);
        dr = pow(rr, power - 1.0) * power * dr + 1.0;
        float zr = pow(rr, power);
        theta *= power;
        phi *= power;
        z = zr * float3(sin(theta) * cos(phi), sin(phi) * sin(theta), cos(theta));
        z += pos;
    }
    return 0.5 * log(max(r, 1e-5)) * r / max(dr, 1e-5);
}

float3 tetraNormalMandelbulb(float3 p, float power) {
    float e = 0.0018;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * mandelbulbDE(p + k.xyy * e, power, dummy) +
        k.yyx * mandelbulbDE(p + k.yyx * e, power, dummy) +
        k.yxy * mandelbulbDE(p + k.yxy * e, power, dummy) +
        k.xxx * mandelbulbDE(p + k.xxx * e, power, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderMandelbulb(float3 ro, float3 rd, constant SceneUniforms &u) {
    float power = clamp(uPower(u) + (uAudioBass(u) - 0.4) * 1.5 * uModWarp(u), 4.0, 12.0);
    if (!isfinite(power)) power = 8.0;
    float t = 0.0;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 64; i++) {
        p = ro + rd * t;
        float d = mandelbulbDE(p, power, trap);
        glowAcc += exp(-12.0 * abs(d)) * 0.015;
        if (d < 0.0015 * (1.0 + t * 0.4)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.85, 0.004, 0.32);
        if (t > 12.0) break;
    }
    float3 col = float3(0.005, 0.006, 0.012);
    if (hit) {
        float3 n = tetraNormalMandelbulb(p, power);
        float ndl = clamp(dot(n, safeNormalize(float3(0.5, 0.7, -0.4), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float3 base = pal(hitTrap * 0.55 + 0.1 * uOnset(u), u);
        float fres = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.5);
        col = base * (0.15 + 0.85 * ndl) + pal(hitTrap + 0.3, u) * fres;
        col += pal(0.9, u) * uGlow(u) * uModGlow(u) * 0.3;
    }
    col += pal(t * 0.1, u) * glowAcc * (0.5 + uAudioMid(u));
    return col;
}

// MARK: - Kaleidoscopic IFS

float ifsDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    trap = 1e5;
    float scale = 1.0;
    int mode = int(uIfsMode(u) + 0.5);
    float rotA = uCameraPhase(u) * 0.15 + uAudioMid(u) * 0.4;
    p.xy = rot(p.xy, rotA);
    p.xz = rot(p.xz, rotA * 0.7);
    int iters = 6 + int(uFold(u) * 3.0);
    for (int i = 0; i < 10; i++) {
        if (i >= iters) break;
        p = abs(p);
        if (mode <= 0) {
            // tetrahedral
            if (p.x + p.y < 0.0) p.xy = -p.yx;
            if (p.x + p.z < 0.0) p.xz = -p.zx;
            if (p.y + p.z < 0.0) p.yz = -p.zy;
        } else if (mode == 1) {
            // octahedral
            if (p.x < p.y) p.xy = p.yx;
            if (p.x < p.z) p.xz = p.zx;
            if (p.y < p.z) p.yz = p.zy;
        } else {
            // icosahedral-ish
            float3 n = normalize(float3(1.0, 1.618, 0.0));
            p -= 2.0 * min(0.0, dot(p, n)) * n;
            n = normalize(float3(0.0, 1.0, 1.618));
            p -= 2.0 * min(0.0, dot(p, n)) * n;
            n = normalize(float3(1.618, 0.0, 1.0));
            p -= 2.0 * min(0.0, dot(p, n)) * n;
            p = abs(p);
        }
        p.xy = rot(p.xy, 0.4 + uTwist(u) * 0.5 + uAudioHigh(u) * 0.2);
        p = p * 1.45 - float3(0.55, 0.35, 0.45) * (1.0 + 0.1 * uAudioBass(u) * uModPulse(u));
        scale *= 1.45;
        trap = min(trap, length(p) / scale);
    }
    float dBox = length(max(abs(p) - float3(0.35), 0.0)) / scale;
    float dEdge = min(min(abs(p.x), abs(p.y)), abs(p.z)) / scale;
    return min(dBox, dEdge + 0.01);
}

float3 tetraNormalIFS(float3 p, constant SceneUniforms &u) {
    float e = 0.0022;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * ifsDE(p + k.xyy * e, u, dummy) +
        k.yyx * ifsDE(p + k.yyx * e, u, dummy) +
        k.yxy * ifsDE(p + k.yxy * e, u, dummy) +
        k.xxx * ifsDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderIFS(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.0;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 60; i++) {
        p = ro + rd * t;
        float d = ifsDE(p, u, trap);
        glowAcc += exp(-22.0 * abs(d)) * 0.02;
        if (d < 0.0015 * (1.0 + t * 0.4)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.7, 0.005, 0.34);
        if (t > 14.0) break;
    }
    float3 col = pal(0.0, u) * 0.03;
    if (hit) {
        float3 n = tetraNormalIFS(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.2, 0.9, 0.3), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        col = pal(hitTrap * 2.0, u) * (0.2 + 0.8 * ndl);
        col += pal(0.5, u) * pow(1.0 - ndl, 2.0) * (0.4 + uGlow(u));
    }
    col += pal(0.3 + glowAcc, u) * glowAcc * (1.0 + uGlow(u) * uModGlow(u));
    return col;
}

// MARK: - Apollonian / Kleinian

float apollonianDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    trap = 1e5;
    float scale = 1.0;
    float pulse = 1.0 + 0.08 * uAudioBass(u) * uModPulse(u) + 0.04 * sin(uTime(u));
    p *= pulse;
    p.xy = rot(p.xy, uCameraPhase(u) * 0.05);
    int iters = 7 + int(uFold(u) * 2.0);
    for (int i = 0; i < 10; i++) {
        if (i >= iters) break;
        p = -1.0 + 2.0 * fract(0.5 * p + 0.5);
        float r2 = max(dot(p, p), 1e-4);
        float k = (1.15 + 0.1 * uWarp(u)) / r2;
        p *= k;
        scale *= k;
        trap = min(trap, r2);
    }
    return 0.25 * abs(p.y) / max(scale, 1e-4);
}

float3 tetraNormalApollonian(float3 p, constant SceneUniforms &u) {
    float e = 0.002;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * apollonianDE(p + k.xyy * e, u, dummy) +
        k.yyx * apollonianDE(p + k.yyx * e, u, dummy) +
        k.yxy * apollonianDE(p + k.yxy * e, u, dummy) +
        k.xxx * apollonianDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderApollonian(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.0;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 64; i++) {
        p = ro + rd * t;
        float d = apollonianDE(p, u, trap);
        glowAcc += exp(-16.0 * abs(d)) * 0.012;
        if (d < 0.0015 * (1.0 + t * 0.4)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.8, 0.0045, 0.36);
        if (t > 16.0) break;
    }
    float3 col = pal(0.08, u) * 0.04;
    if (hit) {
        float3 n = tetraNormalApollonian(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(-0.4, 0.6, 0.5), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        col = pal(hitTrap * 0.8 + t * 0.02, u) * (0.18 + 0.82 * ndl);
        col += pal(0.75, u) * uGlow(u) * 0.25;
    }
    float fog = 1.0 - exp(-0.07 * t);
    col += pal(t * 0.05, u) * glowAcc;
    col = mix(col, pal(0.15 + uAudioSub(u) * 0.2, u) * 0.12, fog);
    return col;
}

// MARK: - Domain-warped plasma

float3 renderPlasma(float2 uv, constant SceneUniforms &u) {
    float t = uCameraPhase(u) * (0.55 + uAudioBass(u) * uModCamera(u) * 0.12);
    float2 p = uv * (2.4 + 0.4 * uPulsate(u) * uAudioBass(u));
    float warp = 0.6 + uWarp(u) * uModWarp(u);
    float2 q = p;
    q += warp * float2(
        fbm(float3(p * 1.3, t * 0.2)),
        fbm(float3(p * 1.3 + 5.2, t * 0.18))
    );
    q += 0.45 * float2(
        sin(q.y * 2.2 + t + uAudioMid(u)),
        cos(q.x * 2.0 - t * 0.8)
    );
    float v = 0.0;
    v += sin(q.x * 3.1 + t);
    v += sin((q.y * 2.7 - t * 1.1));
    v += sin((q.x + q.y) * 2.4 + t * 0.7);
    v += sin(length(q) * 4.0 - t * 1.4 + uAudioHigh(u));
    v += 0.6 * fbm(float3(q * 1.8, t * 0.3));
    v += 0.25 * uAudioAir(u) * sin(q.x * 18.0 + t * 4.0);
    float n = 0.5 + 0.5 * sin(v * 1.6);
    float3 col = pal(n + uOnset(u) * 0.15, u);
    col += pal(n + 0.33, u) * uGlow(u) * 0.15 * uAudioBass(u);
    return col;
}

// MARK: - Liquid Chrome Metaballs

float sminChrome(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / max(k, 1e-4), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float liquidChromeDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float fly = uCameraPhase(u);
    float swell = 0.18 + 0.10 * uAudioBass(u) * uModPulse(u);
    float3 c0 = float3(sin(fly * 0.7), 0.25 * sin(fly * 0.9), cos(fly * 0.55)) * (0.55 + swell);
    float3 c1 = float3(cos(fly * 0.62 + 1.7), 0.35 * cos(fly * 0.8), sin(fly * 0.48 + 0.6)) * (0.62 + swell);
    float3 c2 = float3(sin(fly * 0.51 + 2.4), -0.28 * sin(fly * 0.66), cos(fly * 0.73 + 1.1)) * (0.48 + 0.08 * uAudioMid(u));
    float3 c3 = float3(-0.35 + 0.2 * sin(fly * 0.4), 0.42 * cos(fly * 0.58), 0.15 * sin(fly * 0.9));
    float d = sdSphere(p - c0, 0.42 + 0.06 * uPulsate(u));
    d = sminChrome(d, sdSphere(p - c1, 0.36 + 0.05 * uAudioBass(u)), 0.38);
    d = sminChrome(d, sdSphere(p - c2, 0.30), 0.32);
    d = sminChrome(d, sdSphere(p - c3, 0.26 + 0.04 * uOnset(u)), 0.28);
    trap = min(min(length(p - c0), length(p - c1)), min(length(p - c2), length(p - c3)));
    return d;
}

float3 tetraNormalChrome(float3 p, constant SceneUniforms &u) {
    float e = 0.002;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * liquidChromeDE(p + k.xyy * e, u, dummy) +
        k.yyx * liquidChromeDE(p + k.yyx * e, u, dummy) +
        k.yxy * liquidChromeDE(p + k.yxy * e, u, dummy) +
        k.xxx * liquidChromeDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderLiquidChrome(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.0;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 56; i++) {
        p = ro + rd * t;
        float d = liquidChromeDE(p, u, trap);
        if (d < 0.0015 * (1.0 + t * 0.4)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.85, 0.004, 0.32);
        if (t > 10.0) break;
    }
    float3 col = pal(0.05, u) * 0.05;
    if (hit) {
        float3 n = tetraNormalChrome(p, u);
        float3 refl = rd - 2.0 * dot(rd, n) * n;
        float fres = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.2);
        float env = 0.5 + 0.5 * sin(refl.x * 3.0 + refl.y * 2.0 + uCameraPhase(u) * 0.4);
        float shimmer = 0.5 + 0.5 * sin(18.0 * env + uAudioAir(u) * 6.0 + uAudioHigh(u) * 3.0);
        float ndl = clamp(dot(n, safeNormalize(float3(0.4, 0.7, -0.3), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        col = pal(hitTrap * 0.4 + env, u) * (0.12 + 0.55 * ndl);
        col += pal(0.7 + shimmer * 0.2, u) * (0.35 + 0.65 * fres) * (0.55 + 0.45 * shimmer);
        col += pal(0.9, u) * uGlow(u) * uModGlow(u) * 0.25;
    }
    return col;
}

// MARK: - Infinite Fractal Tunnel

float3 renderFractalTunnel(float2 uv, constant SceneUniforms &u) {
    float fly = uCameraPhase(u);
    float2 p = uv;
    float r = max(length(p), 1e-4);
    float a = atan2(p.y, p.x);
    float z = fly * 1.35 + 0.35 / r;
    float ribs = 0.5 + 0.5 * sin(z * 6.0 + uWarp(u) * 2.0);
    float folds = abs(sin(a * (4.0 + floor(uFold(u) * 4.0)) + z * 0.35 + uTwist(u)));
    float wall = mix(ribs, folds, 0.45 + 0.2 * uWarp(u));
    float ringPos = fract(z * 0.35 - fly * 0.2);
    float pulse = exp(-18.0 * abs(ringPos - 0.5)) * (0.35 + uAudioBass(u) + uOnset(u));
    float vign = smoothstep(0.02, 0.55, r);
    float3 col = pal(wall * 0.7 + z * 0.04, u) * (0.18 + 0.82 * wall) * vign;
    col += pal(0.15 + ringPos, u) * pulse * (0.8 + uGlow(u));
    col += pal(0.8, u) * uAudioHigh(u) * 0.08;
    return col;
}

// MARK: - Menger Sponge Cathedral

float mengerDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float fly = uCameraPhase(u);
    p.xy = rot(p.xy, 0.15 * sin(fly * 0.2));
    p = abs(p);
    float scale = 1.0;
    trap = 1e5;
    int iters = 3 + int(clamp(uFold(u) * 2.0, 0.0, 2.0));
    for (int i = 0; i < 5; i++) {
        if (i >= iters) break;
        p = abs(p);
        if (p.x < p.y) p.xy = p.yx;
        if (p.x < p.z) p.xz = p.zx;
        if (p.y < p.z) p.yz = p.zy;
        p = p * 3.0 - float3(2.0, 2.0, 0.0);
        if (p.z < -1.0) p.z += 2.0;
        scale *= 3.0;
        trap = min(trap, length(p) / scale);
    }
    float3 q = abs(p) - float3(1.0);
    float d = (length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0)) / scale;
    return d;
}

float3 tetraNormalMenger(float3 p, constant SceneUniforms &u) {
    float e = 0.0018;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * mengerDE(p + k.xyy * e, u, dummy) +
        k.yyx * mengerDE(p + k.yyx * e, u, dummy) +
        k.yxy * mengerDE(p + k.yxy * e, u, dummy) +
        k.xxx * mengerDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderMenger(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.02;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 56; i++) {
        p = ro + rd * t;
        float d = mengerDE(p, u, trap);
        glowAcc += exp(-10.0 * abs(d)) * (0.012 + 0.02 * uAudioMid(u) + 0.015 * uAudioHigh(u));
        if (d < 0.0015 * (1.0 + t * 0.4)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.8, 0.005, 0.28);
        if (t > 12.0) break;
    }
    float3 col = pal(0.08, u) * 0.05;
    if (hit) {
        float3 n = tetraNormalMenger(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.2, 0.85, 0.25), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float beam = pow(clamp(dot(n, safeNormalize(float3(0.0, 1.0, 0.2), float3(0.0, 1.0, 0.0))), 0.0, 1.0), 3.0);
        col = pal(hitTrap * 0.6, u) * (0.18 + 0.82 * ndl);
        col += pal(0.55, u) * beam * (0.25 + uAudioMid(u) + 0.4 * uAudioHigh(u)) * (0.5 + uGlow(u));
    }
    col += pal(0.3, u) * glowAcc * (0.7 + uGlow(u));
    return col;
}

// MARK: - Truchet Rotozoom Lattice

float truchetCell(float2 p, float seed) {
    float2 g = floor(p);
    float2 f = fract(p) - 0.5;
    float h = hash21(g + seed);
    if (h > 0.5) f.x = -f.x;
    float d1 = abs(length(f - float2(-0.5, -0.5)) - 0.5);
    float d2 = abs(length(f - float2(0.5, 0.5)) - 0.5);
    return min(d1, d2);
}

float3 renderTruchet(float2 uv, constant SceneUniforms &u) {
    float fly = uCameraPhase(u);
    float ang = fly * 0.35 + uTwist(u) * 0.8;
    float zoom = 1.6 + 0.35 * sin(fly * 0.4) + 0.2 * uPulsate(u) * uAudioBass(u);
    float2 p = rot(uv, ang) * zoom;
    float3 col = float3(0.0);
    for (int layer = 0; layer < 3; layer++) {
        float depth = 1.0 + float(layer) * 0.55;
        float2 q = p * depth + float2(fly * 0.15, -fly * 0.11) * float(layer + 1);
        float d = truchetCell(q, float(layer) * 3.1);
        float line = smoothstep(0.08, 0.02, d);
        float tile = hash21(floor(q) + float(layer));
        float3 layerCol = pal(tile + float(layer) * 0.17 + uPalettePhase(u) * 0.05, u);
        col += layerCol * line * (0.55 / depth);
        col += layerCol * 0.04 * (1.0 - float(layer) * 0.2);
    }
    col += pal(0.7, u) * uOnset(u) * 0.12;
    return col;
}

float shockwaveRing(float radius, float age, float width) {
    if (age > 4.0) return 0.0;
    float front = age * 1.35;
    return exp(-width * abs(radius - front)) * exp(-age * 0.85);
}

float allShockwaves(float radius, constant SceneUniforms &u) {
    return shockwaveRing(radius, uWaveAge0(u), 14.0)
        + shockwaveRing(radius, uWaveAge1(u), 14.0)
        + shockwaveRing(radius, uWaveAge2(u), 14.0);
}

// MARK: - Ferrofluid Orb

float ferroSpikeLobe(float3 n, float3 dir, float sharpness) {
    float c = clamp(dot(n, dir), 0.0, 1.0);
    return pow(max(c, 1e-5), sharpness);
}

float ferroSpikeField(float3 n, float phase) {
    // Smooth conical magnetic lobes. Sharpness stays finite so the field is
    // steep but still marchable once the SDF is Lipschitz-scaled.
    float3 a = safeNormalize(float3(0.15 * sin(phase * 0.35), 1.0, 0.08 * cos(phase * 0.27)), float3(0.0, 1.0, 0.0));
    float spikes = 0.0;
    spikes = max(spikes, ferroSpikeLobe(n, float3(1.0, 0.0, 0.0), 18.0));
    spikes = max(spikes, ferroSpikeLobe(n, float3(-1.0, 0.0, 0.0), 18.0));
    spikes = max(spikes, ferroSpikeLobe(n, float3(0.0, 1.0, 0.0), 18.0));
    spikes = max(spikes, ferroSpikeLobe(n, float3(0.0, -1.0, 0.0), 18.0));
    spikes = max(spikes, ferroSpikeLobe(n, float3(0.0, 0.0, 1.0), 18.0));
    spikes = max(spikes, ferroSpikeLobe(n, float3(0.0, 0.0, -1.0), 18.0));
    float3 d0 = safeNormalize(float3(1.0, 1.0, 1.0), a);
    float3 d1 = safeNormalize(float3(-1.0, 1.0, 1.0), a);
    float3 d2 = safeNormalize(float3(1.0, -1.0, 1.0), a);
    float3 d3 = safeNormalize(float3(1.0, 1.0, -1.0), a);
    spikes = max(spikes, ferroSpikeLobe(n, d0, 22.0));
    spikes = max(spikes, ferroSpikeLobe(n, d1, 22.0));
    spikes = max(spikes, ferroSpikeLobe(n, d2, 22.0));
    spikes = max(spikes, ferroSpikeLobe(n, d3, 22.0));
    spikes = max(spikes, ferroSpikeLobe(n, -d0, 22.0));
    spikes = max(spikes, ferroSpikeLobe(n, -d1, 22.0));
    spikes = max(spikes, ferroSpikeLobe(n, -d2, 22.0));
    spikes = max(spikes, ferroSpikeLobe(n, -d3, 22.0));
    return clamp(spikes, 0.0, 1.0);
}

float ferroDrive(constant SceneUniforms &u) {
    float pulse = clamp(uDrumPulse(u), 0.0, 1.0);
    float bass = clamp(uAudioBass(u), 0.0, 1.0);
    float snap = clamp(uAudioHigh(u), 0.0, 1.0);
    return clamp(pulse * 0.92 + bass * 0.28 + snap * 0.18, 0.0, 1.0);
}

float ferroRadius(float3 n, constant SceneUniforms &u) {
    float phase = uCameraPhase(u);
    float breath = 0.016 * sin(phase * 1.15) + 0.010 * sin(phase * 1.9 + n.y * 2.4 + n.x * 1.3);
    float drive = ferroDrive(u);
    float spikes = ferroSpikeField(n, phase);
    // Quiet: sleek orb with a whisper of undulation. Hits: conical spikes, not a uniform inflate.
    float idle = 0.70 + breath + 0.025 * clamp(uAudioBass(u), 0.0, 1.0) + 0.035 * spikes;
    float grown = drive * (0.045 + 0.32 * spikes);
    return clamp(idle + grown, 0.62, 1.12);
}

float ferrofluidDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float3 q = p;
    q.xz = rot(q.xz, uCameraPhase(u) * 0.12);
    q.xy = rot(q.xy, uCameraPhase(u) * 0.05);
    float r = length(q);
    float3 n = safeNormalize(q, float3(0.0, 1.0, 0.0));
    float radius = ferroRadius(n, u);
    trap = ferroSpikeField(n, uCameraPhase(u));
    // Radial displacement is not a Euclidean SDF. Scale by a Lipschitz bound
    // so sharp cones cannot be stepped over.
    float drive = ferroDrive(u);
    float lipschitz = 1.15 + 7.5 * drive;
    float bound = r - 1.16;
    float displaced = (r - radius) / lipschitz;
    return max(displaced, bound * 0.35);
}

float3 tetraNormalFerro(float3 p, constant SceneUniforms &u) {
    float e = 0.0016;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * ferrofluidDE(p + k.xyy * e, u, dummy) +
        k.yyx * ferrofluidDE(p + k.yyx * e, u, dummy) +
        k.yxy * ferrofluidDE(p + k.yxy * e, u, dummy) +
        k.xxx * ferrofluidDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderFerrofluid(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.02;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    float glowAcc = 0.0;
    for (int i = 0; i < 64; i++) {
        p = ro + rd * t;
        float bound = length(p) - 1.18;
        if (bound > 0.08) {
            t += bound * 0.85;
            if (t > 8.0) break;
            continue;
        }
        float d = ferrofluidDE(p, u, trap);
        glowAcc += exp(-16.0 * abs(d)) * (0.010 + 0.016 * uGlow(u));
        if (d < 0.0012 * (1.0 + t * 0.35)) {
            hit = true;
            break;
        }
        t += clamp(d * 0.45, 0.0025, 0.16);
        if (t > 8.0) break;
    }
    float pulse = clamp(uDrumPulse(u), 0.0, 1.0);
    float3 col = pal(0.06, u) * 0.07;
    float3 sampleP = ro + rd * min(t, 4.5);
    float radial = length(sampleP);
    float corona = exp(-7.5 * abs(radial - 0.78)) * (0.22 + 0.55 * pulse + 0.18 * uAudioBass(u));
    corona += allShockwaves(radial, u) * (0.28 + pulse);
    col += pal(0.78, u) * corona;
    col += pal(0.4, u) * glowAcc * (0.65 + uGlow(u));
    if (hit) {
        float3 n = tetraNormalFerro(p, u);
        float3 light = safeNormalize(float3(0.42, 0.78, -0.38), float3(0.0, 1.0, 0.0));
        float3 halfV = safeNormalize(light - rd, float3(0.0, 1.0, 0.0));
        float ndl = clamp(dot(n, light), 0.0, 1.0);
        float spec = pow(max(dot(n, halfV), 1e-5), 56.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.6);
        float3 refl = reflect(rd, n);
        float3 env = pal(0.42 + 0.28 * refl.y + 0.12 * refl.x, u);
        float tip = clamp(trap, 0.0, 1.0);
        float3 metal = mix(pal(0.18 + tip * 0.45, u), env, 0.62);
        col = metal * (0.22 + 0.58 * ndl);
        col += pal(0.92, u) * spec * (0.75 + 0.35 * uGlow(u));
        col += pal(0.68, u) * fres * (0.50 + 0.45 * pulse + 0.25 * uGlow(u));
        col += pal(0.85, u) * tip * (0.12 + 0.70 * pulse);
    }
    return sanitizeRGB(col);
}

// MARK: - Shockwave Cyber Terrain

float terrainHeight(float2 xz, constant SceneUniforms &u) {
    float h = 0.18 * sin(xz.x * 1.7 + uCameraPhase(u) * 0.2) * cos(xz.y * 1.3);
    h += 0.08 * sin(xz.x * 4.2) * sin(xz.y * 3.6);
    float r = length(xz);
    h += 0.22 * allShockwaves(r, u);
    float ridge = abs(sin(xz.x * 3.0) * sin(xz.y * 3.0));
    h += ridge * uAudioHigh(u) * 0.16;
    return h;
}

float terrainDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float h = terrainHeight(p.xz, u);
    trap = h;
    return (p.y - h) * 0.65;
}

float3 renderTerrain(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.05;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    for (int i = 0; i < 56; i++) {
        p = ro + rd * t;
        float d = terrainDE(p, u, trap);
        if (d < 0.002 * (1.0 + t * 0.35)) {
            hit = true;
            break;
        }
        t += clamp(d * 0.7, 0.01, 0.35);
        if (t > 18.0) break;
    }
    float fog = 1.0 - exp(-0.06 * t);
    float3 col = pal(0.55, u) * 0.08;
    if (hit) {
        float2 g = p.xz;
        float grid = smoothstep(0.04, 0.0, abs(fract(g.x * 1.5) - 0.5) - 0.46)
            + smoothstep(0.04, 0.0, abs(fract(g.y * 1.5) - 0.5) - 0.46);
        float contour = smoothstep(0.03, 0.0, abs(fract(trap * 6.0) - 0.5) - 0.46);
        col = pal(trap * 0.8 + length(g) * 0.05, u) * (0.2 + 0.5 * grid);
        col += pal(0.15, u) * (grid + contour) * (0.55 + uGlow(u));
        col += pal(0.85, u) * allShockwaves(length(g), u) * 0.8;
    }
    col = mix(col, pal(0.6, u) * 0.12, fog);
    return col;
}

// MARK: - Laser Ribbon

float3 renderLaserRibbon(float2 uv, constant SceneUniforms &u) {
    float fly = uCameraPhase(u);
    float pulse = uDrumPulse(u);
    float3 col = pal(0.02, u) * 0.03;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float2 p = rot(uv, fly * (0.12 + fi * 0.05) + uTwist(u));
        float bend = 0.18 * uAudioBass(u) * sin(p.x * 3.0 + fly);
        float jag = pulse * 0.12 * sin(p.x * 28.0 + fly * 4.0 + fi);
        float y = 0.22 * sin(p.x * (2.0 + fi) + fly * 0.7 + fi) + bend + jag;
        float d = abs(p.y - y);
        float ribbon = exp(-42.0 * d);
        col += pal(0.2 + fi * 0.25 + pulse * 0.2, u) * ribbon * (0.7 + uGlow(u));
    }
    float r = length(uv);
    col += pal(0.75, u) * allShockwaves(r * 1.6, u) * (0.4 + pulse);
    return col;
}

// MARK: - Cymatic Mandala

float3 renderCymatic(float2 uv, constant SceneUniforms &u) {
    float fly = uCameraPhase(u);
    float2 p = rot(uv, fly * 0.08);
    float r = length(p);
    float a = atan2(p.y, p.x);
    float m = 4.0 + floor(uFold(u) * 4.0);
    float n = 3.0 + floor(uWarp(u) * 3.0);
    float plate = sin(m * a) * cos(n * r * 6.0 - fly * 0.4);
    float waves = allShockwaves(r * 2.2, u);
    float field = abs(plate) + waves;
    float ridge = smoothstep(0.15, 0.85, field);
    float3 col = pal(field * 0.5 + a * 0.05, u) * (0.12 + 0.88 * ridge);
    col += pal(0.8, u) * waves * (0.5 + uDrumPulse(u));
    col *= smoothstep(1.25, 0.15, r);
    return col;
}

// MARK: - Spectrum Arena

float arenaPillarHeight(float3 p, constant SceneUniforms &u, thread float &level) {
    float ang = atan2(p.z, p.x);
    float sector = 6.2831853 / 20.0;
    float id = floor((ang + 3.14159265) / sector);
    float band = fract(id / 20.0);
    float low = mix(uAudioSub(u), uAudioBass(u), 0.55);
    float high = mix(uAudioMid(u), uAudioAir(u), band);
    level = mix(low, high, band);
    float idle = 0.42 + 0.10 * sin(uCameraPhase(u) * 0.7 + id * 0.55);
    return idle + level * 1.25 + uAudioBass(u) * 0.28 + uDrumPulse(u) * 0.85;
}

float arenaDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float level = 0.0;
    float h = arenaPillarHeight(p, u, level);
    float ringR = 1.42;
    float radial = abs(length(p.xz) - ringR) - 0.17;
    float height = abs(p.y - h * 0.5) - h * 0.5;
    float pillar = max(radial, height);

    float floorD = p.y + 0.04;
    float dais = max(length(p.xz) - 0.72, abs(p.y - 0.06) - 0.06);
    float d = min(pillar, min(floorD, dais));
    trap = (pillar <= floorD && pillar <= dais) ? (0.15 + level) : (p.y < 0.12 ? -1.0 : -0.4);
    return d;
}

float3 tetraNormalArena(float3 p, constant SceneUniforms &u) {
    float e = 0.003;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * arenaDE(p + k.xyy * e, u, dummy) +
        k.yyx * arenaDE(p + k.yyx * e, u, dummy) +
        k.yxy * arenaDE(p + k.yxy * e, u, dummy) +
        k.xxx * arenaDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderArena(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.04;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    float glowAcc = 0.0;
    for (int i = 0; i < 56; i++) {
        p = ro + rd * t;
        float d = arenaDE(p, u, trap);
        glowAcc += exp(-10.0 * abs(d)) * (0.012 + 0.02 * uGlow(u));
        if (d < 0.002 * (1.0 + t * 0.3)) {
            hit = true;
            break;
        }
        t += clamp(max(d, 0.0) * 0.72, 0.008, 0.28);
        if (t > 12.0) break;
    }
    float3 sky = pal(0.08 + 0.04 * uAudioMid(u), u) * 0.22;
    float3 col = sky;
    float radial = length((ro + rd * min(t, 7.0)).xz);
    float sweep = allShockwaves(radial, u);
    col += pal(0.72, u) * sweep * (0.55 + uDrumPulse(u) * 1.1);
    col += pal(0.35, u) * glowAcc * (0.8 + uGlow(u));
    if (hit) {
        float3 n = tetraNormalArena(p, u);
        float3 light = safeNormalize(float3(0.25, 0.95, 0.15), float3(0.0, 1.0, 0.0));
        float ndl = clamp(dot(n, light), 0.0, 1.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.2);
        if (trap < 0.0) {
            float rings = 0.5 + 0.5 * sin(length(p.xz) * 9.0 - uCameraPhase(u) * 1.4);
            float grid = smoothstep(0.045, 0.0, abs(fract(p.x * 1.8) - 0.5) - 0.46)
                + smoothstep(0.045, 0.0, abs(fract(p.z * 1.8) - 0.5) - 0.46);
            col = pal(0.18 + rings * 0.25, u) * (0.32 + 0.40 * ndl);
            col += pal(0.55, u) * grid * (0.55 + uGlow(u) * 0.4);
            col += pal(0.85, u) * sweep * (0.95 + uDrumPulse(u));
            col += pal(0.4, u) * (0.28 + 0.35 * uAudioBass(u));
        } else {
            float level = max(trap - 0.15, 0.0);
            col = pal(level * 0.85 + 0.1, u) * (0.28 + 0.72 * ndl);
            col += pal(0.92, u) * fres * (0.45 + uGlow(u));
            col += pal(0.65, u) * (0.22 + level * 0.55 + uDrumPulse(u) * 0.7);
            col += pal(0.8, u) * sweep * 0.8;
        }
    }
    float fog = 1.0 - exp(-0.045 * t);
    col = mix(col, pal(0.12, u) * 0.18, fog);
    return sanitizeRGB(col);
}

// MARK: - Voronoi Crystal Bio-Lattice

float3 renderVoronoiCrystal(float2 uv, constant SceneUniforms &u) {
    float fly = uCameraPhase(u);
    float2 p = uv * (2.6 + 0.35 * uPulsate(u));
    p = rot(p, fly * 0.08 + uTwist(u) * 0.15);
    p += 0.12 * float2(sin(fly * 0.4), cos(fly * 0.33));
    float2 n = floor(p);
    float2 f = fract(p);
    float md = 8.0;
    float md2 = 8.0;
    float2 cell = float2(0.0);
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            float2 g = float2(float(i), float(j));
            float2 o = hash22(n + g);
            o = 0.5 + 0.42 * sin(fly * 0.55 + 6.2831853 * o + uAudioMid(u));
            float2 r = g + o - f;
            float d = dot(r, r);
            if (d < md) {
                md2 = md;
                md = d;
                cell = n + g;
            } else if (d < md2) {
                md2 = d;
            }
        }
    }
    float edge = sqrt(max(md2, 1e-5)) - sqrt(max(md, 1e-5));
    float vein = smoothstep(0.10, 0.0, edge);
    float body = 1.0 - smoothstep(0.0, 0.55, sqrt(max(md, 1e-5)));
    float tile = hash21(cell);
    float radius = length(uv);
    float shock = allShockwaves(radius * 2.1, u);
    float pulse = uDrumPulse(u);
    float refract = 0.5 + 0.5 * sin(tile * 12.0 + fly * 0.6 + uWarp(u) * 2.0);
    float3 glass = pal(tile * 0.7 + refract * 0.2, u);
    float3 col = glass * (0.16 + 0.55 * body);
    col += pal(tile + 0.35, u) * vein * (0.85 + uGlow(u) * 0.7 + pulse * 0.8);
    col += pal(0.8, u) * shock * (0.55 + pulse) * (0.35 + vein);
    col += pal(0.2, u) * uAudioBass(u) * 0.12;
    col *= 0.85 + 0.15 * sin(fly + tile * 8.0);
    return sanitizeRGB(col);
}

// MARK: - Solar Flare Plasma Core

float solarDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float fly = uCameraPhase(u);
    float3 q = p;
    q.xz = rot(q.xz, fly * 0.18);
    q.xy = rot(q.xy, fly * 0.07);
    float r = length(q);
    float turb = fbm(q * (1.6 + uWarp(u) * 0.6) + float3(0.0, fly * 0.25, 0.0));
    float core = r - (0.62 + 0.08 * uAudioBass(u) + 0.06 * uDrumPulse(u) + 0.10 * turb);
    float shell = abs(r - (0.92 + 0.05 * sin(fly * 0.8))) - (0.035 + 0.02 * uAudioMid(u));
    trap = turb;
    return min(core, shell);
}

float3 tetraNormalSolar(float3 p, constant SceneUniforms &u) {
    float e = 0.003;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * solarDE(p + k.xyy * e, u, dummy) +
        k.yyx * solarDE(p + k.yyx * e, u, dummy) +
        k.yxy * solarDE(p + k.yxy * e, u, dummy) +
        k.xxx * solarDE(p + k.xxx * e, u, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderSolarCore(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.05;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    float glowAcc = 0.0;
    float corona = 0.0;
    for (int i = 0; i < 52; i++) {
        p = ro + rd * t;
        float d = solarDE(p, u, trap);
        float r = length(p);
        glowAcc += exp(-8.0 * abs(d)) * (0.016 + 0.02 * uGlow(u));
        corona += exp(-3.2 * max(r - 0.7, 0.0)) * 0.018;
        if (d < 0.002 * (1.0 + t * 0.35)) {
            hit = true;
            break;
        }
        t += clamp(d * 0.7, 0.008, 0.28);
        if (t > 10.0) break;
    }
    float3 col = pal(0.05, u) * 0.05;
    float shock = allShockwaves(length(ro + rd * min(t, 5.0)), u);
    col += pal(0.15 + trap, u) * corona * (1.1 + uAudioBass(u) + uDrumPulse(u));
    col += pal(0.7, u) * shock * (0.4 + uDrumPulse(u));
    if (hit) {
        float3 n = tetraNormalSolar(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.3, 0.7, -0.4), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.0);
        col = pal(trap * 0.8 + 0.12, u) * (0.35 + 0.65 * ndl);
        col += pal(0.55, u) * fres * (0.7 + uGlow(u));
        col += pal(0.9, u) * (0.25 + uDrumPulse(u) * 0.8 + uAudioBass(u) * 0.35);
    }
    // Magnetic arcs: cheap analytic loops around the core.
    float3 mid = ro + rd * min(t, 3.2);
    float arcR = length(mid.xy);
    float arc = exp(-28.0 * abs(arcR - (0.95 + 0.08 * sin(uCameraPhase(u) + mid.z * 3.0))));
    arc *= 0.5 + 0.5 * sin(atan2(mid.y, mid.x) * 5.0 + uCameraPhase(u) * 1.3);
    col += pal(0.42, u) * max(arc, 0.0) * (0.45 + uAudioHigh(u) + uDrumPulse(u) * 0.5);
    col += pal(t * 0.08, u) * glowAcc * (0.7 + uGlow(u));
    return sanitizeRGB(col);
}

// MARK: - Hyperbolic Escher Kaleidoscope

float2 poincareFold(float2 p, constant SceneUniforms &u) {
    float fly = uCameraPhase(u);
    p = rot(p, fly * 0.11 + uTwist(u) * 0.2);
    float sides = 5.0 + floor(uFold(u) * 3.0);
    float ang = atan2(p.y, p.x);
    float rad = length(p);
    float sector = 6.2831853 / max(sides, 3.0);
    ang = abs(fmod(ang + 3.14159265, sector) - sector * 0.5);
    p = float2(cos(ang), sin(ang)) * rad;
    for (int i = 0; i < 5; i++) {
        float r2 = max(dot(p, p), 1e-5);
        if (r2 > 0.98) {
            p *= 0.98 / sqrt(r2);
        }
        // Hyperbolic inversion through a moving geodesic circle.
        float2 c = float2(0.42 + 0.08 * sin(fly * 0.3 + float(i)), 0.18 * cos(fly * 0.21));
        float2 d = p - c;
        float k = (0.22 + 0.06 * uWarp(u)) / max(dot(d, d), 1e-4);
        p = c + d * k;
        p = abs(p);
        if (p.x < p.y) p = p.yx;
    }
    return p;
}

float3 renderHyperbolicEscher(float2 uv, constant SceneUniforms &u) {
    float2 p = uv * (1.15 + 0.15 * uPulsate(u) * uAudioBass(u));
    float disk = length(p);
    float2 q = poincareFold(p, u);
    float filigree = 0.0;
    float2 z = q;
    for (int i = 0; i < 6; i++) {
        z = abs(z) / max(dot(z, z), 1e-4) - float2(0.55 + 0.08 * uWarp(u), 0.42);
        filigree += exp(-18.0 * abs(z.x * z.y));
        z = rot(z, 0.7 + uTwist(u) * 0.15);
    }
    float bands = 0.5 + 0.5 * sin(length(q) * 18.0 - uCameraPhase(u) * 0.8 + uPalettePhase(u));
    float edge = smoothstep(1.05, 0.72, disk);
    float shock = allShockwaves(disk * 1.8, u);
    float3 col = pal(bands * 0.6 + filigree * 0.08 + q.x, u) * (0.18 + 0.72 * bands);
    col += pal(0.25 + filigree * 0.05, u) * filigree * (0.35 + uGlow(u) * 0.4);
    col += pal(0.85, u) * shock * (0.4 + uDrumPulse(u));
    col *= edge;
    col += pal(0.1, u) * (1.0 - edge) * 0.08;
    return sanitizeRGB(col);
}

// MARK: - Cyber Rain Vault

float3 renderCyberVault(float2 uv, constant SceneUniforms &u) {
    float fly = uCameraPhase(u) * (1.15 + 0.55 * uDrumPulse(u) + 0.25 * uAudioBass(u));
    float2 p = uv;
    float horizon = 0.08;
    float3 col = pal(0.04, u) * 0.14;
    // Perspective corridor walls and floor.
    float z = 1.0 / max(abs(p.y - horizon) + 0.08, 0.04);
    float x = p.x * z;
    float scroll = fly * 1.6;
    float lane = abs(fract(x * 0.35) - 0.5);
    float wall = smoothstep(0.48, 0.18, abs(p.x) * z * 0.12);
    float floorMask = smoothstep(horizon + 0.02, horizon - 0.35, p.y);
    float ceilMask = smoothstep(horizon - 0.02, horizon + 0.55, p.y);

    float rain = 0.0;
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float colX = (hash11(fi * 3.1) - 0.5) * 2.4;
        float speed = 0.7 + hash11(fi * 5.7) * 1.1;
        float y = fract(p.y * 0.8 + scroll * speed + hash11(fi * 9.2));
        float streak = exp(-70.0 * abs(p.x - colX * (0.35 + 0.4 * z * 0.08)));
        streak *= smoothstep(0.0, 0.15, y) * smoothstep(1.0, 0.55, y);
        rain += streak * (0.45 + 0.55 * hash11(fi + floor(scroll * speed)));
    }
    float bars = smoothstep(0.08, 0.0, lane) * (0.35 + 0.65 * fract(z * 0.25 - scroll * 0.2));
    float grid = smoothstep(0.04, 0.0, abs(fract(x * 0.5) - 0.5) - 0.46)
        + smoothstep(0.04, 0.0, abs(fract((p.y - horizon) * z * 0.35 - scroll * 0.15) - 0.5) - 0.46);

    col += pal(0.2 + z * 0.03, u) * wall * (0.12 + 0.25 * bars);
    col += pal(0.55, u) * rain * (0.7 + uGlow(u) + uDrumPulse(u) * 0.6);
    col += pal(0.75, u) * bars * wall * 0.35;
    float3 floorCol = pal(0.3 + grid * 0.2, u) * (0.10 + 0.28 * grid);
    floorCol += pal(0.6, u) * rain * 0.35;
    floorCol += pal(0.85, u) * allShockwaves(abs(p.x) * 1.4 + z * 0.05, u) * (0.4 + uDrumPulse(u));
    col = mix(col, floorCol, floorMask);
    col += pal(0.15, u) * ceilMask * 0.08;
    float fog = exp(-0.18 * z);
    col = mix(pal(0.08, u) * 0.12, col, fog);
    col += pal(0.9, u) * uDrumPulse(u) * 0.12;
    return sanitizeRGB(col);
}

float3 renderSceneColor(int scene, float2 uv, constant SceneUniforms &u) {
    float fly = uCameraPhase(u);
    if (scene == 5) return renderPlasma(uv, u);
    if (scene == 7) return renderFractalTunnel(uv, u);
    if (scene == 9) return renderTruchet(uv, u);
    if (scene == 12) return renderLaserRibbon(uv, u);
    if (scene == 13) return renderCymatic(uv, u);
    if (scene == 15) return renderVoronoiCrystal(uv, u);
    if (scene == 17) return renderHyperbolicEscher(uv, u);
    if (scene == 18) return renderCyberVault(uv, u);

    float3 ro;
    float3 ta;
    if (scene == 0) {
        float ang = fly * 0.42;
        float ring = 1.18 + 0.06 * sin(fly * 0.3);
        ro = float3(cos(ang) * ring, 0.16 * sin(fly * 0.55), sin(ang) * ring);
        ta = float3(cos(ang + 0.55) * ring, 0.04 * cos(fly * 0.4), sin(ang + 0.55) * ring);
    } else if (scene == 1) {
        float ang = fly * 0.22;
        ro = float3(sin(ang) * 2.15, 0.35 + 0.18 * sin(fly * 0.31), cos(ang) * 2.15);
        ta = float3(0.0, 0.15, 0.0);
    } else if (scene == 2) {
        float drift = 0.15 * uAudioMid(u);
        ro = float3(sin(fly * 0.2) * (2.2 + drift), cos(fly * 0.17) * 0.6, cos(fly * 0.2) * (2.2 + drift));
        ta = float3(0.0);
    } else if (scene == 3) {
        ro = float3(sin(fly * 0.18) * 0.4, cos(fly * 0.14) * 0.3, -2.6 + sin(fly * 0.1) * 0.3);
        ta = float3(0.0);
    } else if (scene == 6) {
        float ang = fly * 0.28;
        ro = float3(sin(ang) * 2.4, 0.35 * sin(fly * 0.33), cos(ang) * 2.4);
        ta = float3(0.0);
    } else if (scene == 8) {
        ro = float3(0.15 * sin(fly * 0.12), 0.2, -2.4 + 0.15 * sin(fly * 0.08));
        ta = float3(0.0, 0.1, 0.6);
    } else if (scene == 10) {
        float ang = fly * 0.11;
        ro = float3(sin(ang) * 2.42, 0.28 + 0.05 * sin(fly * 0.27), -cos(ang) * 2.42);
        ta = float3(0.0, 0.02, 0.0);
    } else if (scene == 11) {
        ro = float3(0.0, 1.15, -2.2 + 0.15 * sin(fly * 0.1));
        ta = float3(0.0, 0.2, 2.4);
    } else if (scene == 14) {
        float ang = fly * 0.10;
        ro = float3(sin(ang) * 2.05, 1.92, cos(ang) * 2.05);
        ta = float3(0.0, 0.28, 0.0);
    } else if (scene == 16) {
        float ang = fly * 0.16;
        ro = float3(sin(ang) * 2.35, 0.28 * sin(fly * 0.27), cos(ang) * 2.35);
        ta = float3(0.0);
    } else {
        ro = float3(sin(fly * 0.12) * 0.5, cos(fly * 0.1) * 0.4, -2.8 + 0.2 * sin(fly * 0.07));
        ta = float3(0.0, 0.0, 0.4);
    }
    float zoom = 1.35 - 0.25 * uPulsate(u) * uModPulse(u) * uAudioBass(u);
    if (scene == 10) zoom = 1.06 - 0.06 * uPulsate(u) * uAudioBass(u);
    if (scene == 14) zoom = 0.92 - 0.08 * uPulsate(u) * uAudioBass(u);
    if (scene == 16) zoom = 1.15 - 0.12 * uPulsate(u) * uAudioBass(u);
    float3 rd = cameraRay(uv, ro, ta, zoom);
    if (scene == 0) return renderHilbert(ro, rd, u);
    if (scene == 1) return renderLSystem(ro, rd, u);
    if (scene == 2) return renderMandelbulb(ro, rd, u);
    if (scene == 3) return renderIFS(ro, rd, u);
    if (scene == 6) return renderLiquidChrome(ro, rd, u);
    if (scene == 8) return renderMenger(ro, rd, u);
    if (scene == 10) return renderFerrofluid(ro, rd, u);
    if (scene == 11) return renderTerrain(ro, rd, u);
    if (scene == 14) return renderArena(ro, rd, u);
    if (scene == 16) return renderSolarCore(ro, rd, u);
    return renderApollonian(ro, rd, u);
}

fragment float4 sceneFragment(
    VertexOut in [[stage_in]],
    constant SceneUniforms &u [[buffer(0)]]
) {
    float2 res = max(uResolution(u), float2(1.0));
    float2 uv = (in.uv * res - 0.5 * res) / res.y;
    int scene = int(uSceneIndex(u) + 0.5);
    float3 col = renderSceneColor(scene, uv, u);
    float blend = clamp(uCrossfade(u), 0.0, 1.0);
    int outgoing = int(uOutgoingScene(u) + 0.5);
    if (blend < 0.999 && outgoing != scene) {
        float3 prev = renderSceneColor(outgoing, uv, u);
        col = mix(prev, col, blend);
    }
    col = sanitizeRGB(col);
    col = clamp(col, 0.0, 8.0);
    return float4(col, 1.0);
}
