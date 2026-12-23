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
    q.xz = rot(q.xz, uTime(u) * 0.11 * (0.35 + uCameraSpeed(u)));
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
        dr = pow(r, power - 1.0) * power * dr + 1.0;
        float zr = pow(r, power);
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
    float rotA = uTime(u) * 0.15 * (0.5 + uCameraSpeed(u)) + uAudioMid(u) * 0.4;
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
    p.xy = rot(p.xy, uTime(u) * 0.05);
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
    float t = uTime(u) * (0.25 + uCameraSpeed(u) * 0.4 + uAudioBass(u) * uModCamera(u) * 0.3);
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

fragment float4 sceneFragment(
    VertexOut in [[stage_in]],
    constant SceneUniforms &u [[buffer(0)]]
) {
    float2 res = max(uResolution(u), float2(1.0));
    float2 uv = (in.uv * res - 0.5 * res) / res.y;
    int scene = int(uSceneIndex(u) + 0.5);
    float speed = uCameraSpeed(u) * (1.0 + uModCamera(u) * (uAudioBass(u) * 0.8 + uOnset(u) * 0.5));
    float fly = uTime(u) * (0.35 + speed);

    float3 col = float3(0.0);
    if (scene == 5) {
        col = renderPlasma(uv, u);
    } else {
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
        } else {
            ro = float3(sin(fly * 0.12) * 0.5, cos(fly * 0.1) * 0.4, -2.8 + 0.2 * sin(fly * 0.07));
            ta = float3(0.0, 0.0, 0.4);
        }
        float zoom = 1.35 - 0.25 * uPulsate(u) * uModPulse(u) * uAudioBass(u);
        float3 rd = cameraRay(uv, ro, ta, zoom);
        if (scene == 0) col = renderHilbert(ro, rd, u);
        else if (scene == 1) col = renderLSystem(ro, rd, u);
        else if (scene == 2) col = renderMandelbulb(ro, rd, u);
        else if (scene == 3) col = renderIFS(ro, rd, u);
        else col = renderApollonian(ro, rd, u);
    }

    col = sanitizeRGB(col);
    col = clamp(col, 0.0, 8.0);
    return float4(col, 1.0);
}
