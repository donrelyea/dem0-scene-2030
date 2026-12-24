#include "Common.metal"

vertex VertexOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 pos[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    VertexOut out;
    out.position = float4(pos[vid], 0.0, 1.0);
    out.uv = pos[vid] * 0.5 + 0.5;
    return out;
}

// MARK: - Hilbert Torus

float hilbertLattice(float2 uv, constant SceneUniforms &u) {
    float2 p = uv;
    float d = 1e5;
    float scale = 1.0;
    int iters = 3 + int(clamp(uFold(u) * 2.0, 0.0, 2.0));
    for (int i = 0; i < 5; i++) {
        if (i >= iters) break;
        p = abs(p);
        if (p.x < p.y) p = p.yx;
        p -= float2(0.55, 0.35);
        p = rot(p, 0.55 + uTwist(u) * 0.2 + 0.08 * float(i));
        p *= 1.65;
        scale *= 1.65;
        float line = min(abs(p.x), abs(p.y)) / scale;
        d = min(d, line);
    }
    return d;
}

float hilbertTorusDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float majorR = 3.0;
    float minorR = 1.25 + 0.04 * uAudioBass(u) * uModPulse(u);
    // Inside the tube, distance to the wall is the negated solid torus SDF.
    float wall = -sdTorus(p, float2(majorR, minorR));

    float radial = length(p.xz);
    float ang = atan2(p.z, p.x);
    float tubeAng = atan2(p.y, radial - majorR);
    float2 latticeUV = float2(ang * 2.4, tubeAng * 1.8);
    latticeUV += float2(uCameraPhase(u) * 0.15, uWarp(u) * 0.2);
    float lattice = hilbertLattice(latticeUV, u);
    float tubeR = mix(0.018, 0.038, uTubeRadius(u));
    // Thin orthogonal tubes sitting just inside the tunnel wall.
    float tubes = (lattice - tubeR) * minorR;
    float nearWall = wall - 0.10;
    float latticeSolid = max(tubes, -nearWall);

    trap = lattice;
    return min(wall, latticeSolid);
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
        glowAcc += exp(-18.0 * abs(d)) * 0.006;
        if (d < 0.0012 * (1.0 + t * 0.35)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.55, 0.004, 0.22);
        if (t > 16.0) break;
    }
    glowAcc = min(glowAcc, 0.22);
    float3 col = pal(0.04, u) * 0.025;
    if (hit) {
        float3 n = tetraNormalHilbert(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.2, 0.5, -0.4), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.2);
        float lattice = smoothstep(0.08, 0.0, hitTrap);
        float3 base = pal(hitTrap * 1.4 + t * 0.03, u);
        col = base * (0.10 + 0.55 * ndl);
        col += pal(0.55, u) * lattice * (0.45 + 0.25 * uGlow(u));
        col += pal(0.8, u) * fres * 0.28;
    }
    col += pal(0.3, u) * glowAcc;
    float fog = 1.0 - exp(-0.085 * t);
    col = mix(col, pal(0.08, u) * 0.03, fog);
    return sanitizeRGB(col);
}

// MARK: - Organic L-System

float lsystemDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float sway = sin(uCameraPhase(u) * 0.7) * 0.08 * (0.4 + uAudioMid(u));
    p.x += sway;
    p.y += 0.85;

    float bound = length(p) - 3.2;
    if (bound > 0.45) {
        trap = bound;
        return bound;
    }

    trap = 1e5;
    float scale = 1.0;
    float d = 1e5;
    int folds = 5 + int(clamp(uFold(u) * 2.0, 0.0, 2.0));
    float radius = mix(0.045, 0.08, uTubeRadius(u));
    for (int i = 0; i < 7; i++) {
        if (i >= folds) break;
        float3 a = float3(0.0, 0.0, 0.0);
        float3 b = float3(0.0, 0.72, 0.0);
        float tube = sdCapsule(p, a, b, radius / scale) ;
        d = min(d, tube);
        p = abs(p);
        if (p.x < p.z) p.xz = p.zx;
        p.xy = rot(p.xy, 0.62 + uTwist(u) * 0.18);
        p.xz = rot(p.xz, 0.48 + 0.05 * uAudioHigh(u));
        p -= float3(0.16, 0.62, 0.10) * (1.0 + 0.05 * uAudioBass(u));
        p *= 1.38;
        scale *= 1.38;
        radius *= 0.78;
        trap = min(trap, length(p) / scale);
    }
    return d;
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
        glowAcc += exp(-16.0 * max(d, 0.0)) * 0.005;
        if (d < 0.0012 * (1.0 + t * 0.35)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.55, 0.004, 0.20);
        if (t > 14.0) break;
    }
    glowAcc = min(glowAcc, 0.18);
    float3 col = float3(0.01, 0.012, 0.02);
    if (hit) {
        float3 n = tetraNormalLSystem(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(-0.3, 0.75, 0.35), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.4);
        float3 base = pal(hitTrap * 0.8 + p.y * 0.05, u);
        col = base * (0.16 + 0.70 * ndl);
        col += pal(0.7, u) * fres * 0.40;
    }
    col += pal(0.4, u) * glowAcc;
    col = mix(col, float3(0.01, 0.012, 0.018), 1.0 - exp(-0.09 * t));
    return sanitizeRGB(col);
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
        p.xy = rot(p.xy, 0.35 + uTwist(u) * 0.25 + uAudioHigh(u) * 0.08);
        p = p * 1.55 - float3(0.42, 0.62, 0.38) * (1.0 + 0.06 * uAudioBass(u) * uModPulse(u));
        scale *= 1.55;
        trap = min(trap, length(p) / scale);
    }
    // Thin ribs and vault edges rather than a solid glowing mass.
    float3 q = abs(p);
    float column = min(q.x, q.z) / scale;
    float arch = abs(length(float2(q.x, q.y - 0.15)) - 0.28) / scale;
    float rib = min(column, arch);
    float slab = (q.y - 0.02) / scale;
    return min(rib, max(slab, column - 0.01));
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
        glowAcc += exp(-28.0 * abs(d)) * 0.004;
        if (d < 0.0012 * (1.0 + t * 0.3)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.55, 0.003, 0.22);
        if (t > 16.0) break;
    }
    glowAcc = min(glowAcc, 0.30);
    float3 col = float3(0.008, 0.008, 0.014);
    if (hit) {
        float3 n = tetraNormalIFS(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.15, 0.85, 0.25), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float glass = 0.5 + 0.5 * sin(hitTrap * 14.0 + p.y * 2.0);
        col = pal(hitTrap * 1.6 + glass * 0.2, u) * (0.08 + 0.62 * ndl);
        col += pal(0.55 + glass * 0.2, u) * glass * 0.22;
        col += pal(0.8, u) * pow(max(1.0 - ndl, 1e-5), 2.0) * 0.18;
    }
    col += pal(0.35, u) * glowAcc * 0.45;
    col = mix(col, float3(0.006, 0.006, 0.012), 1.0 - exp(-0.07 * t));
    return sanitizeRGB(col);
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
    float3 c4 = float3(0.55 * cos(fly * 0.44 + 0.8), -0.22 * sin(fly * 0.7), 0.48 * sin(fly * 0.5 + 1.4));
    float3 c5 = float3(-0.62 * sin(fly * 0.38), 0.18 * cos(fly * 0.52), -0.40 * cos(fly * 0.61));
    float fuse = 0.16 + 0.08 * uAudioBass(u) * uModPulse(u);
    float d = sdSphere(p - c0, 0.28 + 0.03 * uPulsate(u));
    d = sminChrome(d, sdSphere(p - c1, 0.24 + 0.03 * uAudioBass(u)), fuse);
    d = sminChrome(d, sdSphere(p - c2, 0.22), fuse * 0.9);
    d = sminChrome(d, sdSphere(p - c3, 0.20 + 0.03 * uOnset(u)), fuse * 0.85);
    d = sminChrome(d, sdSphere(p - c4, 0.18), fuse * 0.8);
    d = sminChrome(d, sdSphere(p - c5, 0.17), fuse * 0.75);
    trap = min(length(p - c0), min(length(p - c1), length(p - c2)));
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
        float horizon = smoothstep(-0.2, 0.8, refl.y);
        float3 studio = mix(pal(0.08, u) * 0.15, pal(0.55 + 0.2 * horizon, u), 0.35 + 0.65 * horizon);
        col = studio * (0.18 + 0.35 * ndl);
        col += pal(0.75 + shimmer * 0.15, u) * (0.25 + 0.75 * fres) * (0.45 + 0.40 * shimmer);
        col += float3(0.85) * pow(max(dot(n, safeNormalize(float3(0.4, 0.7, -0.3) - rd, float3(0.0, 1.0, 0.0))), 1e-5), 48.0) * 0.55;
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
        float shaft = exp(-6.0 * length(p.xy)) * (0.004 + 0.006 * uGlow(u));
        glowAcc += exp(-18.0 * abs(d)) * 0.004 + shaft;
        if (d < 0.0012 * (1.0 + t * 0.3)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.62, 0.004, 0.22);
        if (t > 16.0) break;
    }
    glowAcc = min(glowAcc, 0.24);
    float3 col = float3(0.01, 0.008, 0.012);
    if (hit) {
        float3 n = tetraNormalMenger(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.15, 0.9, 0.2), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float beam = pow(max(clamp(1.0 - length(p.xy) * 0.8, 0.0, 1.0), 1e-5), 2.0);
        col = pal(hitTrap * 0.7, u) * (0.08 + 0.70 * ndl);
        col += pal(0.62, u) * beam * (0.12 + 0.25 * uAudioMid(u));
    }
    col += pal(0.45, u) * glowAcc * 0.55;
    col = mix(col, float3(0.008, 0.006, 0.01), 1.0 - exp(-0.08 * t));
    return sanitizeRGB(col);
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
    // Offset by half a cell so the tile boundary does not sit on the screen center.
    float2 p = rot(uv, ang) * zoom + float2(0.5, 0.5);
    float3 col = pal(0.02, u) * 0.03;
    for (int layer = 0; layer < 3; layer++) {
        float depth = 1.0 + float(layer) * 0.55;
        float2 q = p * depth + float2(fly * 0.15, -fly * 0.11) * float(layer + 1);
        float d = truchetCell(q, float(layer) * 3.1);
        float line = smoothstep(0.055, 0.012, d);
        float tile = hash21(floor(q) + float(layer));
        float3 layerCol = pal(tile + float(layer) * 0.17 + uPalettePhase(u) * 0.05, u);
        col += layerCol * line * (0.85 / depth);
        col += layerCol * 0.025 * (1.0 - float(layer) * 0.2);
    }
    col += pal(0.7, u) * uOnset(u) * 0.08;
    return sanitizeRGB(col);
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

float3 ferroConeSpace(float3 p, float3 dir) {
    float3 up = abs(dir.y) > 0.95 ? float3(1.0, 0.0, 0.0) : float3(0.0, 1.0, 0.0);
    float3 x = safeNormalize(cross(up, dir), float3(1.0, 0.0, 0.0));
    float3 z = cross(dir, x);
    return float3(dot(p, x), dot(p, dir), dot(p, z));
}

float ferrofluidDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float3 q = p;
    q.xz = rot(q.xz, uCameraPhase(u) * 0.18);
    float sphereR = 0.85;
    float d = length(q) - sphereR;
    float drive = clamp(uDrumPulse(u) * 0.95 + uAudioBass(u) * 0.22 + uAudioHigh(u) * 0.16, 0.0, 1.0);
    float height = 0.07 + drive * 0.48;
    float baseR = 0.055 + drive * 0.025;
    float phi = 1.6180339;
    float tip = 0.0;
    for (int i = 0; i < 12; i++) {
        float sx = (i & 1) == 0 ? 1.0 : -1.0;
        float sy = (i & 2) == 0 ? 1.0 : -1.0;
        float3 raw;
        if (i < 4) raw = float3(0.0, sy, sx * phi);
        else if (i < 8) raw = float3(sx, sy * phi, 0.0);
        else raw = float3(sx * phi, 0.0, sy);
        float3 dir = safeNormalize(raw, float3(0.0, 1.0, 0.0));
        float3 local = ferroConeSpace(q - dir * (sphereR - 0.02), dir);
        float cone = sdConeY(local, baseR, height);
        float k = 0.045;
        float h = clamp(0.5 + 0.5 * (cone - d) / k, 0.0, 1.0);
        float merged = mix(cone, d, h) - k * h * (1.0 - h);
        if (cone < d) tip = max(tip, 0.35 + drive);
        d = merged;
    }
    trap = tip;
    return d;
}

float3 tetraNormalFerro(float3 p, constant SceneUniforms &u) {
    float e = 0.0015;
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
    for (int i = 0; i < 72; i++) {
        p = ro + rd * t;
        float d = ferrofluidDE(p, u, trap);
        if (d < 0.0010 * (1.0 + t * 0.3)) {
            hit = true;
            break;
        }
        t += clamp(d * 0.45, 0.002, 0.14);
        if (t > 8.0) break;
    }
    float pulse = clamp(uDrumPulse(u), 0.0, 1.0);
    float3 col = float3(0.008, 0.009, 0.014);
    if (hit) {
        float3 n = tetraNormalFerro(p, u);
        float3 light = safeNormalize(float3(0.45, 0.82, -0.32), float3(0.0, 1.0, 0.0));
        float3 halfV = safeNormalize(light - rd, float3(0.0, 1.0, 0.0));
        float ndl = clamp(dot(n, light), 0.0, 1.0);
        float spec = pow(max(dot(n, halfV), 1e-5), 64.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 3.0);
        float3 refl = reflect(rd, n);
        float3 env = mix(float3(0.04, 0.045, 0.06), pal(0.45 + 0.25 * refl.y, u), 0.55);
        float tip = clamp(trap, 0.0, 1.0);
        col = env * (0.22 + 0.48 * ndl);
        col += pal(0.2, u) * (0.10 + 0.16 * ndl);
        col += float3(0.9) * spec * 0.7;
        col += pal(0.7, u) * fres * (0.28 + 0.25 * pulse);
        col += pal(0.9, u) * tip * (0.15 + 0.65 * pulse);
    }
    return sanitizeRGB(col);
}

// MARK: - Shockwave Cyber Terrain

float terrainHeight(float2 xz, constant SceneUniforms &u) {
    float h = 0.28 * sin(xz.x * 0.85 + uCameraPhase(u) * 0.15) * cos(xz.y * 0.7);
    h += 0.12 * sin(xz.x * 2.1) * sin(xz.y * 1.8);
    h += 0.05 * sin(xz.x * 4.4 + xz.y * 3.2);
    float r = length(xz);
    h += 0.16 * allShockwaves(r, u);
    return h;
}

float terrainDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float h = terrainHeight(p.xz, u);
    trap = h;
    return (p.y - h) * 0.35;
}

float3 renderTerrain(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.05;
    float prevT = t;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    for (int i = 0; i < 64; i++) {
        p = ro + rd * t;
        float d = terrainDE(p, u, trap);
        if (d < 0.0015 * (1.0 + t * 0.25)) {
            hit = true;
            break;
        }
        prevT = t;
        t += clamp(d * 0.85, 0.008, 0.28);
        if (t > 22.0) break;
    }
    if (hit) {
        float t0 = prevT;
        float t1 = t;
        for (int b = 0; b < 4; b++) {
            float mid = 0.5 * (t0 + t1);
            float3 mp = ro + rd * mid;
            float h = terrainHeight(mp.xz, u);
            if (mp.y > h) t0 = mid; else t1 = mid;
        }
        t = t1;
        p = ro + rd * t;
        trap = terrainHeight(p.xz, u);
    }
    float3 sky = mix(float3(0.01, 0.012, 0.03), pal(0.62, u) * 0.18, smoothstep(-0.05, 0.25, rd.y));
    float horizon = exp(-18.0 * abs(rd.y - 0.02));
    float3 col = sky + pal(0.7, u) * horizon * 0.35;
    if (hit) {
        float2 g = p.xz;
        float grid = smoothstep(0.035, 0.0, abs(fract(g.x * 1.2) - 0.5) - 0.47)
            + smoothstep(0.035, 0.0, abs(fract(g.y * 1.2) - 0.5) - 0.47);
        float hx = terrainHeight(g + float2(0.04, 0.0), u) - trap;
        float hz = terrainHeight(g + float2(0.0, 0.04), u) - trap;
        float3 n = safeNormalize(float3(-hx, 0.04, -hz), float3(0.0, 1.0, 0.0));
        float ndl = clamp(dot(n, safeNormalize(float3(0.3, 0.8, 0.2), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float wave = allShockwaves(length(g), u);
        col = pal(0.08, u) * (0.04 + 0.16 * ndl);
        col += pal(0.55, u) * grid * (0.55 + 0.25 * uGlow(u));
        col += pal(0.9, u) * wave * (0.7 + uDrumPulse(u));
    }
    float fog = 1.0 - exp(-0.045 * t);
    col = mix(col, float3(0.015, 0.016, 0.03), fog * 0.65);
    return sanitizeRGB(col);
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

float arenaPillarHeight(float id, float band, constant SceneUniforms &u, thread float &level) {
    float low = mix(uAudioSub(u), uAudioBass(u), 0.55);
    float high = mix(uAudioMid(u), uAudioAir(u), band);
    level = mix(low, high, band);
    float idle = 0.55 + 0.12 * sin(uCameraPhase(u) * 0.6 + id * 0.4);
    return idle + level * 2.4 + uAudioBass(u) * 0.35 + uDrumPulse(u) * 1.1;
}

float arenaDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float ringR = 5.0;
    float pillars = 20.0;
    float ang = atan2(p.z, p.x);
    float sector = 6.2831853 / pillars;
    float id = floor((ang + 3.14159265) / sector);
    float localAng = (id + 0.5) * sector - 3.14159265;
    float2 center = float2(cos(localAng), sin(localAng)) * ringR;
    float band = fract(id / pillars);
    float level = 0.0;
    float h = arenaPillarHeight(id, band, u, level);
    float2 dxy = p.xz - center;
    float radial = length(dxy) - 0.28;
    float height = abs(p.y - h * 0.5) - h * 0.5;
    float pillar = max(radial, height);

    float floorD = p.y;
    float d = min(pillar, floorD);
    trap = (pillar < floorD) ? (0.2 + level) : -1.0;
    return d;
}

float3 tetraNormalArena(float3 p, constant SceneUniforms &u) {
    float e = 0.004;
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
    float t = 0.05;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    for (int i = 0; i < 72; i++) {
        p = ro + rd * t;
        float d = arenaDE(p, u, trap);
        if (d < 0.002 * (1.0 + t * 0.2)) {
            hit = true;
            break;
        }
        t += clamp(max(d, 0.0) * 0.7, 0.01, 0.4);
        if (t > 28.0) break;
    }
    float3 col = pal(0.08, u) * 0.06;
    float radial = length((ro + rd * min(t, 16.0)).xz);
    float sweep = allShockwaves(radial * 0.45, u);
    if (hit) {
        float3 n = tetraNormalArena(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.2, 0.95, 0.15), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        if (trap < 0.0) {
            float grid = smoothstep(0.04, 0.0, abs(fract(p.x * 0.7) - 0.5) - 0.47)
                + smoothstep(0.04, 0.0, abs(fract(p.z * 0.7) - 0.5) - 0.47);
            col = pal(0.12, u) * (0.06 + 0.10 * ndl);
            col += pal(0.5, u) * grid * 0.28;
            col += pal(0.85, u) * sweep * (0.55 + uDrumPulse(u));
        } else {
            float level = max(trap - 0.2, 0.0);
            col = pal(level * 0.8 + 0.15, u) * (0.22 + 0.7 * ndl);
            col += pal(0.9, u) * (0.12 + level * 0.45 + uDrumPulse(u) * 0.4);
        }
    }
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
    float core = r - (0.72 + 0.04 * uAudioBass(u) + 0.03 * uDrumPulse(u) + 0.06 * turb);
    trap = turb;
    return core;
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
        glowAcc += exp(-14.0 * abs(d)) * 0.004;
        corona += exp(-4.5 * max(r - 0.78, 0.0)) * 0.006;
        if (d < 0.0015 * (1.0 + t * 0.3)) {
            hit = true;
            break;
        }
        t += clamp(d * 0.6, 0.006, 0.22);
        if (t > 10.0) break;
    }
    glowAcc = min(glowAcc, 0.16);
    corona = min(corona, 0.22);
    float3 col = float3(0.006, 0.007, 0.012);
    float shock = allShockwaves(length(ro + rd * min(t, 5.0)), u);
    col += pal(0.2 + trap, u) * corona * (0.45 + 0.25 * uAudioBass(u));
    col += pal(0.7, u) * shock * (0.18 + uDrumPulse(u) * 0.25);
    if (hit) {
        float3 n = tetraNormalSolar(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.3, 0.7, -0.4), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float cells = fbm(p * 3.4 + float3(0.0, uCameraPhase(u) * 0.2, 0.0));
        float filament = smoothstep(0.42, 0.72, cells);
        float3 shadow = pal(0.08, u) * 0.12;
        float3 hot = pal(0.35 + cells * 0.4, u);
        col = mix(shadow, hot, 0.25 + 0.55 * ndl);
        col += pal(0.75, u) * filament * (0.28 + 0.2 * uDrumPulse(u));
    }
    float3 mid = ro + rd * min(t, 3.4);
    float arcR = length(mid.xy);
    float arc = exp(-36.0 * abs(arcR - (1.05 + 0.08 * sin(uCameraPhase(u) + mid.z * 3.0))));
    arc *= 0.5 + 0.5 * sin(atan2(mid.y, mid.x) * 5.0 + uCameraPhase(u) * 1.3);
    col += pal(0.55, u) * max(arc, 0.0) * (0.22 + uDrumPulse(u) * 0.25);
    col += pal(0.3, u) * glowAcc;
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
    float3 col = pal(0.04, u) * 0.08;
    // Perspective corridor walls and floor.
    float z = 1.0 / max(abs(p.y - horizon) + 0.08, 0.04);
    float x = p.x * z;
    float scroll = fly * 1.6;
    float lane = abs(fract(x * 0.35) - 0.5);
    float wall = smoothstep(0.48, 0.18, abs(p.x) * z * 0.12);
    float floorMask = smoothstep(horizon + 0.02, horizon - 0.35, p.y);
    float ceilMask = smoothstep(horizon - 0.02, horizon + 0.55, p.y);

    float rain = 0.0;
    for (int i = 0; i < 14; i++) {
        float fi = float(i);
        float colX = (hash11(fi * 3.1) - 0.5) * 2.6;
        float speed = 0.8 + hash11(fi * 5.7) * 1.3;
        float y = fract(p.y * 1.1 + scroll * speed + hash11(fi * 9.2));
        float glyph = step(0.35, hash11(fi * 2.7 + floor(y * 12.0 + scroll)));
        float streak = exp(-90.0 * abs(p.x - colX * (0.42 + 0.25 * z * 0.05)));
        streak *= smoothstep(0.0, 0.08, y) * smoothstep(1.0, 0.62, y) * (0.45 + 0.55 * glyph);
        rain += streak * (0.55 + 0.45 * hash11(fi + floor(scroll * speed)));
    }
    float bars = smoothstep(0.08, 0.0, lane) * (0.35 + 0.65 * fract(z * 0.25 - scroll * 0.2));
    float grid = smoothstep(0.04, 0.0, abs(fract(x * 0.5) - 0.5) - 0.46)
        + smoothstep(0.04, 0.0, abs(fract((p.y - horizon) * z * 0.35 - scroll * 0.15) - 0.5) - 0.46);

    col += pal(0.2 + z * 0.03, u) * wall * (0.16 + 0.32 * bars);
    col += pal(0.55, u) * rain * (1.05 + uGlow(u) * 0.4 + uDrumPulse(u) * 0.45);
    col += pal(0.75, u) * bars * wall * 0.45;
    float3 floorCol = pal(0.3 + grid * 0.2, u) * (0.08 + 0.22 * grid);
    floorCol += pal(0.6, u) * rain * 0.55;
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
        float ang = fly * 0.28;
        float ring = 3.0;
        ro = float3(cos(ang) * ring, 0.0, sin(ang) * ring);
        ta = float3(cos(ang + 0.42) * ring, 0.02 * sin(fly * 0.4), sin(ang + 0.42) * ring);
    } else if (scene == 1) {
        float ang = fly * 0.16;
        ro = float3(sin(ang) * 4.4, 0.55 + 0.12 * sin(fly * 0.25), cos(ang) * 4.4);
        ta = float3(0.0, 0.35, 0.0);
    } else if (scene == 2) {
        float drift = 0.15 * uAudioMid(u);
        ro = float3(sin(fly * 0.2) * (2.2 + drift), cos(fly * 0.17) * 0.6, cos(fly * 0.2) * (2.2 + drift));
        ta = float3(0.0);
    } else if (scene == 3) {
        ro = float3(sin(fly * 0.12) * 0.25, 0.15 + cos(fly * 0.1) * 0.08, -3.6);
        ta = float3(0.0, 0.2, 0.8);
    } else if (scene == 6) {
        float ang = fly * 0.28;
        ro = float3(sin(ang) * 2.4, 0.35 * sin(fly * 0.33), cos(ang) * 2.4);
        ta = float3(0.0);
    } else if (scene == 8) {
        ro = float3(0.08 * sin(fly * 0.1), 0.05, -3.4 + 0.1 * sin(fly * 0.07));
        ta = float3(0.0, 0.05, 1.2);
    } else if (scene == 10) {
        float ang = fly * 0.10;
        ro = float3(sin(ang) * 2.7, 0.35, -cos(ang) * 2.7);
        ta = float3(0.0);
    } else if (scene == 11) {
        ro = float3(0.0, 1.55, -3.4 + 0.12 * sin(fly * 0.08));
        ta = float3(0.0, 0.15, 3.2);
    } else if (scene == 14) {
        ro = float3(0.0, 6.0, -12.0);
        ta = float3(0.0, 1.0, 0.0);
    } else if (scene == 16) {
        float ang = fly * 0.12;
        ro = float3(sin(ang) * 2.8, 0.2 * sin(fly * 0.2), cos(ang) * 2.8);
        ta = float3(0.0);
    } else {
        ro = float3(sin(fly * 0.12) * 0.5, cos(fly * 0.1) * 0.4, -2.8 + 0.2 * sin(fly * 0.07));
        ta = float3(0.0, 0.0, 0.4);
    }
    float zoom = 1.35 - 0.25 * uPulsate(u) * uModPulse(u) * uAudioBass(u);
    if (scene == 0) zoom = 1.05;
    if (scene == 1) zoom = 1.25;
    if (scene == 3) zoom = 1.15;
    if (scene == 10) zoom = 1.18;
    if (scene == 14) zoom = 1.05;
    if (scene == 16) zoom = 1.28;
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
