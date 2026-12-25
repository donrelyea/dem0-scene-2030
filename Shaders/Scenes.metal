#include "Common.metal"

vertex VertexOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 pos[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    VertexOut out;
    out.position = float4(pos[vid], 0.0, 1.0);
    out.uv = pos[vid] * 0.5 + 0.5;
    return out;
}

// MARK: - Hilbert Torus

float hilbertChannel(float2 uv) {
    // Recursive square-meander / Hilbert-like orthogonal channels in torus UV.
    float2 p = uv;
    float d = 1e5;
    float scale = 1.0;
    for (int i = 0; i < 4; i++) {
        float2 cell = floor(p);
        float2 f = fract(p) - 0.5;
        float h = hash21(cell + float(i) * 3.1);
        if (h > 0.5) f.x = -f.x;
        float path = min(abs(f.x), abs(f.y + 0.15 * (h - 0.5)));
        // Orthogonal elbow
        float elbow = abs(length(f - float2(sign(f.x) * 0.5, sign(f.y) * 0.5)) - 0.5);
        d = min(d, min(path, elbow) / scale);
        p = p * 2.0 + float2(0.5, 0.25);
        scale *= 2.0;
    }
    return d;
}

float hilbertTorusDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float3 q = p;
    q.yz = rot(q.yz, 0.52);
    q.xz = rot(q.xz, uCameraPhase(u) * 0.18 + uTwist(u) * 0.15);
    float majorR = 1.35;
    float minorR = 0.52 * (1.0 + 0.06 * uAudioBass(u) * uModPulse(u));
    float torus = sdTorus(q, float2(majorR, minorR));
    float radial = length(q.xz);
    float tor = atan2(q.z, q.x);
    float pol = atan2(q.y, radial - majorR);
    float2 uv = float2(tor * 1.6, pol * 1.15);
    float channel = hilbertChannel(uv);
    trap = channel;
    // Recess the channels slightly into the torus skin.
    float carved = torus + 0.035 * smoothstep(0.045, 0.0, channel);
    return carved;
}

float3 tetraNormalHilbert(float3 p, constant SceneUniforms &u) {
    float e = 0.0022;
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
    float t = 0.04;
    float trap = 0.0;
    float hitTrap = 0.0;
    bool hit = false;
    float3 p = ro;
    for (int i = 0; i < 72; i++) {
        p = ro + rd * t;
        float d = hilbertTorusDE(p, u, trap);
        if (d < 0.0012 * (1.0 + t * 0.3)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.7, 0.004, 0.22);
        if (t > 12.0) break;
    }
    float3 col = float3(0.01, 0.012, 0.02);
    if (hit) {
        float3 n = tetraNormalHilbert(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.35, 0.7, -0.4), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.4);
        float trace = smoothstep(0.05, 0.0, hitTrap);
        float pulse = 0.55 + 0.45 * sin(uCameraPhase(u) * 2.0 + hitTrap * 20.0 + uPalettePhase(u));
        col = pal(0.18 + 0.12 * ndl, u) * (0.10 + 0.46 * ndl);
        col += pal(0.42 + 0.38 * pulse, u) * trace * (1.05 + 0.4 * pulse);
        col += pal(0.78, u) * fres * 0.48;
    }
    return sanitizeRGB(col);
}

// MARK: - Organic L-System

float lsystemWrap(float angle) {
    return angle - 6.2831853 * floor(angle / 6.2831853);
}

float2 rotCS(float2 p, float c, float s) {
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

bool intersectSphere(float3 ro, float3 rd, float3 center, float radius, thread float &tNear, thread float &tFar) {
    float3 oc = ro - center;
    float b = dot(oc, rd);
    float c = dot(oc, oc) - radius * radius;
    float disc = b * b - c;
    if (disc < 0.0) return false;
    float s = sqrt(max(disc, 0.0));
    tNear = -b - s;
    tFar = -b + s;
    return tFar > 0.0;
}

struct LSystemCache {
    float growth;
    float swayC;
    float swayS;
    float grow[6];
    float len[6];
    float tiltC[6];
    float tiltS[6];
    float r1[6];
    float r2[6];
};

LSystemCache makeLSystemCache(constant SceneUniforms &u) {
    LSystemCache cache;
    float phase = uCameraPhase(u);
    float bloom = 0.5 + 0.5 * cos(phase * 1.35);
    float level = mix(2.8, 5.8, bloom);
    level += 0.25 * clamp(uAudioBass(u), 0.0, 1.0) + 0.30 * clamp(uDrumPulse(u), 0.0, 1.0);
    cache.growth = clamp(level, 2.8, 5.8);
    float sway = 0.045 * sin(phase * 1.1);
    cache.swayC = cos(sway);
    cache.swayS = sin(sway);
    float twist = lsystemWrap(uTwist(u));
    float twistSin = sin(twist);
    float r1 = 0.12;
    float r2 = 0.075;
    for (int i = 0; i < 6; i++) {
        cache.grow[i] = (i == 0) ? 1.0 : clamp(cache.growth - float(i), 0.0, 1.0);
        cache.len[i] = (i == 0 ? 1.20 : 0.92) * max(cache.grow[i], i == 0 ? 1.0 : 0.0);
        float tilt = (0.52 + 0.04 * twistSin + 0.02 * float(i)) * max(cache.grow[i], 0.35);
        cache.tiltC[i] = cos(tilt);
        cache.tiltS[i] = sin(tilt);
        cache.r1[i] = max(r1, 0.022);
        cache.r2[i] = max(r2, 0.018);
        r1 = max(r2, 0.022);
        r2 = max(r2 * 0.58, 0.018);
    }
    return cache;
}

float lsystemDE(float3 p, thread LSystemCache &cache, thread float &trap) {
    p.xz = rotCS(p.xz, cache.swayC, cache.swayS);
    p.y += 1.45;
    float d = 1e5;
    float scale = 1.0;
    trap = 0.0;
    for (int i = 0; i < 6; i++) {
        if (cache.grow[i] > 0.001) {
            float3 a = float3(0.0, 0.0, 0.0);
            float3 b = float3(0.0, max(cache.len[i], 0.02), 0.0);
            float tube = sdRoundCone(p, a, b, cache.r1[i], cache.r2[i]) / scale;
            if (tube < d) {
                d = tube;
                trap = float(i);
            }
        }
        p = abs(p);
        if (p.x < p.z) p.xz = p.zx;
        p.xy = rotCS(p.xy, cache.tiltC[i], cache.tiltS[i]);
        p.y -= max(cache.len[i], 0.02);
        p *= 1.32;
        scale *= 1.32;
    }
    float bud = (length(p) - 0.035) / scale;
    if (bud < d && cache.growth > 5.2) {
        d = bud;
        trap = 5.0;
    }
    return d;
}

float3 tetraNormalLSystem(float3 p, thread LSystemCache &cache) {
    float e = 0.0025;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * lsystemDE(p + k.xyy * e, cache, dummy) +
        k.yyx * lsystemDE(p + k.yyx * e, cache, dummy) +
        k.yxy * lsystemDE(p + k.yxy * e, cache, dummy) +
        k.xxx * lsystemDE(p + k.xxx * e, cache, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 renderLSystem(float3 ro, float3 rd, constant SceneUniforms &u) {
    LSystemCache cache = makeLSystemCache(u);
    float3 col = mix(pal(0.05, u) * 0.10, pal(0.42, u) * 0.22, clamp(rd.y * 0.45 + 0.35, 0.0, 1.0));
    float tNear = 0.0;
    float tFar = 0.0;
    if (!intersectSphere(ro, rd, float3(0.0, 0.0, 0.0), 2.55, tNear, tFar)) {
        return sanitizeRGB(col);
    }
    float t = max(0.04, tNear);
    float tStop = min(tFar, 12.0);
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitGen = 0.0;
    for (int i = 0; i < 40; i++) {
        p = ro + rd * t;
        float d = lsystemDE(p, cache, trap);
        float eps = 0.004 * (1.0 + t * 0.4);
        if (d < eps) {
            hit = true;
            hitGen = trap;
            break;
        }
        t += max(d * 0.80, eps);
        if (t > tStop) break;
    }
    if (hit) {
        float3 n = tetraNormalLSystem(p, cache);
        float3 light = safeNormalize(float3(0.35, 0.82, -0.28), float3(0.0, 1.0, 0.0));
        float3 halfV = safeNormalize(light - rd, float3(0.0, 1.0, 0.0));
        float ndl = clamp(dot(n, light), 0.0, 1.0);
        float spec = pow(max(dot(n, halfV), 1e-5), 36.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.0);
        float radial = length(p.xz);
        float hue = fract(uPalettePhase(u) + hitGen * 0.15 + radial * 0.10 + p.y * 0.06);
        float tip = smoothstep(3.5, 5.0, hitGen);
        col = pal(hue, u) * (0.38 + 0.72 * ndl);
        col += pal(hue + 0.08, u) * spec * 0.4;
        col += pal(hue + 0.2, u) * fres * 0.5;
        col += pal(fract(hue + 0.35), u) * tip * (0.55 + 0.25 * uDrumPulse(u));
    }
    return sanitizeRGB(col);
}

// MARK: - Standalone L-System Tree (no kaleidoscope)

float3 lsystemTreeSide(float3 dir) {
    float3 up = abs(dir.y) < 0.92 ? float3(0.0, 1.0, 0.0) : float3(1.0, 0.0, 0.0);
    return safeNormalize(cross(dir, up), float3(1.0, 0.0, 0.0));
}

float3 lsystemTreeChildDirCS(float3 dir, float3 side, float azC, float azS, float tiltC, float tiltS) {
    float3 bitangent = safeNormalize(cross(dir, side), float3(0.0, 0.0, 1.0));
    float3 axis = safeNormalize(azC * side + azS * bitangent, side);
    return safeNormalize(dir * tiltC + axis * tiltS, dir);
}

float lsystemTreeSegLen(int gen) {
    if (gen <= 1) return 0.78;
    if (gen == 2) return 0.58;
    if (gen == 3) return 0.44;
    if (gen == 4) return 0.34;
    return 0.26;
}

float lsystemTreeReach(int gen) {
    float reach = 0.08;
    for (int g = gen + 1; g <= 5; g++) {
        reach += lsystemTreeSegLen(g);
    }
    return reach;
}

void lsystemTreeConsider(thread float &d, thread float &trap, float cone, float gen) {
    if (cone < d) {
        d = cone;
        trap = gen;
    }
}

struct LSystemTreeCache {
    float growth;
    float swayC;
    float swayS;
    float grow[6];
    float len[6];
    float tiltC[6];
    float tiltS[6];
    float azC[18];
    float azS[18];
    float budR;
};

LSystemTreeCache makeLSystemTreeCache(constant SceneUniforms &u) {
    LSystemTreeCache cache;
    float bloom = 0.5 + 0.5 * cos(uTime(u) * 1.25663706);
    float level = mix(2.2, 5.8, bloom);
    level += 0.28 * clamp(uAudioBass(u), 0.0, 1.0) + 0.34 * clamp(uDrumPulse(u), 0.0, 1.0);
    cache.growth = clamp(level, 2.2, 5.8);
    float sway = 0.028 * sin(uCameraPhase(u) * 0.9);
    cache.swayC = cos(sway);
    cache.swayS = sin(sway);
    float twist = lsystemWrap(uTwist(u));
    cache.grow[0] = 1.0;
    cache.len[0] = 1.05;
    cache.tiltC[0] = 1.0;
    cache.tiltS[0] = 0.0;
    for (int g = 1; g <= 5; g++) {
        cache.grow[g] = clamp(cache.growth - float(g), 0.0, 1.0);
        cache.len[g] = max(lsystemTreeSegLen(g) * cache.grow[g], 0.02);
        float tilt = 0.52 + 0.016 * float(g);
        cache.tiltC[g] = cos(tilt);
        cache.tiltS[g] = sin(tilt);
        for (int child = 0; child < 3; child++) {
            float az = float(child) * 2.0943951 + twist * 0.42 + 0.19 * float(g);
            cache.azC[g * 3 + child] = cos(az);
            cache.azS[g * 3 + child] = sin(az);
        }
    }
    cache.budR = mix(0.022, 0.034, clamp((cache.growth - 4.6) / 1.2, 0.0, 1.0));
    return cache;
}

float lsystemTreeDE(float3 p, thread LSystemTreeCache &cache, thread float &trap) {
    p.xz = rotCS(p.xz, cache.swayC, cache.swayS);

    float bound = length(p - float3(0.0, 0.2, 0.0)) - 2.6;
    if (bound > 0.12) {
        trap = 0.0;
        return bound;
    }

    float d = 1e5;
    trap = 0.0;
    float3 trunkA = float3(0.0, -1.35, 0.0);
    float3 trunkDir = float3(0.0, 1.0, 0.0);
    float3 trunkB = trunkA + trunkDir * cache.len[0];
    lsystemTreeConsider(d, trap, sdRoundCone(p, trunkA, trunkB, 0.13, 0.08), 0.0);

    for (int i = 0; i < 3; i++) {
        if (cache.grow[1] < 0.001) break;
        float3 dir1 = lsystemTreeChildDirCS(trunkDir, float3(1.0, 0.0, 0.0), cache.azC[3 + i], cache.azS[3 + i], cache.tiltC[1], cache.tiltS[1]);
        float3 a1 = trunkB;
        float3 b1 = a1 + dir1 * cache.len[1];
        float r11 = 0.08;
        float r12 = max(r11 * 0.64, 0.022);
        if (length(p - a1) - cache.len[1] - r11 < d + 0.04) {
            lsystemTreeConsider(d, trap, sdRoundCone(p, a1, b1, r11, r12), 1.0);
        }
        if (cache.grow[1] < 0.985 || length(p - b1) - lsystemTreeReach(1) > d + 0.08) continue;
        float3 side1 = lsystemTreeSide(dir1);

        for (int j = 0; j < 3; j++) {
            if (cache.grow[2] < 0.001) break;
            float3 dir2 = lsystemTreeChildDirCS(dir1, side1, cache.azC[6 + j], cache.azS[6 + j], cache.tiltC[2], cache.tiltS[2]);
            float3 a2 = b1;
            float3 b2 = a2 + dir2 * cache.len[2];
            float r21 = max(r12, 0.020);
            float r22 = max(r21 * 0.64, 0.022);
            if (length(p - a2) - cache.len[2] - r21 < d + 0.04) {
                lsystemTreeConsider(d, trap, sdRoundCone(p, a2, b2, r21, r22), 2.0);
            }
            if (cache.grow[2] < 0.985 || length(p - b2) - lsystemTreeReach(2) > d + 0.08) continue;
            float3 side2 = lsystemTreeSide(dir2);

            for (int k = 0; k < 3; k++) {
                if (cache.grow[3] < 0.001) break;
                float3 dir3 = lsystemTreeChildDirCS(dir2, side2, cache.azC[9 + k], cache.azS[9 + k], cache.tiltC[3], cache.tiltS[3]);
                float3 a3 = b2;
                float3 b3 = a3 + dir3 * cache.len[3];
                float r31 = max(r22, 0.020);
                float r32 = max(r31 * 0.64, 0.022);
                if (length(p - a3) - cache.len[3] - r31 < d + 0.04) {
                    lsystemTreeConsider(d, trap, sdRoundCone(p, a3, b3, r31, r32), 3.0);
                }
                if (cache.grow[3] < 0.985 || length(p - b3) - lsystemTreeReach(3) > d + 0.08) continue;
                float3 side3 = lsystemTreeSide(dir3);

                for (int m = 0; m < 3; m++) {
                    if (cache.grow[4] < 0.001) break;
                    float3 dir4 = lsystemTreeChildDirCS(dir3, side3, cache.azC[12 + m], cache.azS[12 + m], cache.tiltC[4], cache.tiltS[4]);
                    float3 a4 = b3;
                    float3 b4 = a4 + dir4 * cache.len[4];
                    float r41 = max(r32, 0.020);
                    float r42 = max(r41 * 0.64, 0.022);
                    if (length(p - a4) - cache.len[4] - r41 < d + 0.04) {
                        lsystemTreeConsider(d, trap, sdRoundCone(p, a4, b4, r41, r42), 4.0);
                    }
                    if (cache.growth > 4.6) {
                        lsystemTreeConsider(d, trap, length(p - b4) - cache.budR, 5.0);
                    }
                    if (cache.grow[4] < 0.985 || length(p - b4) - lsystemTreeReach(4) > d + 0.08) continue;
                    float3 side4 = lsystemTreeSide(dir4);

                    for (int n = 0; n < 3; n++) {
                        if (cache.grow[5] < 0.001) break;
                        float3 dir5 = lsystemTreeChildDirCS(dir4, side4, cache.azC[15 + n], cache.azS[15 + n], cache.tiltC[5], cache.tiltS[5]);
                        float3 a5 = b4;
                        float3 b5 = a5 + dir5 * cache.len[5];
                        float r51 = max(r42, 0.020);
                        float r52 = max(r51 * 0.64, 0.022);
                        if (length(p - a5) - cache.len[5] - r51 < d + 0.04) {
                            lsystemTreeConsider(d, trap, sdRoundCone(p, a5, b5, r51, r52), 5.0);
                        }
                        if (cache.grow[5] > 0.45 && cache.growth > 4.8) {
                            lsystemTreeConsider(d, trap, length(p - b5) - cache.budR, 5.0);
                        }
                    }
                }
            }
        }
    }
    return d;
}

float3 tetraNormalLSystemTree(float3 p, thread LSystemTreeCache &cache) {
    float e = 0.0024;
    float2 k = float2(1.0, -1.0);
    float dummy;
    float3 n =
        k.xyy * lsystemTreeDE(p + k.xyy * e, cache, dummy) +
        k.yyx * lsystemTreeDE(p + k.yyx * e, cache, dummy) +
        k.yxy * lsystemTreeDE(p + k.yxy * e, cache, dummy) +
        k.xxx * lsystemTreeDE(p + k.xxx * e, cache, dummy);
    return safeNormalize(n, float3(0.0, 1.0, 0.0));
}

float3 shadeLSystemTreeGround(float3 p, float3 rd, constant SceneUniforms &u) {
    float3 n = float3(0.0, 1.0, 0.0);
    float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.4);
    float radial = length(p.xz);
    float glow = exp(-1.8 * radial);
    float mirror = 0.5 + 0.5 * sin(p.x * 3.4 + p.z * 2.6 + uCameraPhase(u) * 0.4);
    float3 col = pal(0.10, u) * 0.16;
    col += pal(0.28, u) * glow * 0.46;
    col += pal(0.52 + 0.20 * mirror, u) * fres * 0.34;
    col += pal(0.76, u) * glow * fres * 0.20;
    return col;
}

float3 renderLSystemTree(float3 ro, float3 rd, constant SceneUniforms &u) {
    LSystemTreeCache cache = makeLSystemTreeCache(u);
    float skyT = clamp(rd.y * 0.55 + 0.42, 0.0, 1.0);
    float3 sky = mix(pal(0.12, u) * 0.18, pal(0.58, u) * 0.28, skyT);
    sky += pal(0.78, u) * exp(-16.0 * abs(rd.y + 0.02)) * 0.16;
    float3 col = sky;

    float tGround = 1e5;
    bool hitGround = false;
    if (rd.y < -1e-4) {
        float tg = (-1.38 - ro.y) / rd.y;
        if (tg > 0.02 && tg < 14.0) {
            tGround = tg;
            hitGround = true;
        }
    }

    float tNear = 0.0;
    float tFar = 0.0;
    bool hitSphere = intersectSphere(ro, rd, float3(0.0, 0.2, 0.0), 2.6, tNear, tFar);
    bool hitTree = false;
    float hitGen = 0.0;
    float tTree = 1e5;
    float3 pTree = ro;
    if (hitSphere) {
        float t = max(0.02, tNear);
        float tStop = min(tFar, 12.0);
        float trap = 0.0;
        for (int i = 0; i < 40; i++) {
            float3 p = ro + rd * t;
            float d = lsystemTreeDE(p, cache, trap);
            float eps = 0.004 * (1.0 + t * 0.4);
            if (d < eps) {
                hitTree = true;
                hitGen = trap;
                tTree = t;
                pTree = p;
                break;
            }
            t += max(d * 0.80, eps);
            if (t > tStop) break;
        }
    }

    if (hitTree && (!hitGround || tTree <= tGround + 0.01)) {
        float3 n = tetraNormalLSystemTree(pTree, cache);
        float3 key = safeNormalize(float3(0.38, 0.84, -0.30), float3(0.0, 1.0, 0.0));
        float3 rimL = safeNormalize(float3(-0.55, 0.22, 0.62), float3(0.0, 1.0, 0.0));
        float3 halfV = safeNormalize(key - rd, float3(0.0, 1.0, 0.0));
        float ndl = clamp(dot(n, key), 0.0, 1.0);
        float rim = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.1);
        float spec = pow(max(dot(n, halfV), 1e-5), 34.0);
        float heightT = clamp((pTree.y + 1.35) / 2.80, 0.0, 1.0);
        float hue = clamp(0.03 + 0.90 * heightT + hitGen * 0.04, 0.02, 0.98);
        float tip = smoothstep(3.6, 5.0, hitGen);
        col = pal(hue, u) * (0.46 + 0.82 * ndl);
        col += pal(clamp(hue + 0.12, 0.0, 1.0), u) * spec * 0.42;
        col += pal(clamp(hue + 0.22, 0.0, 1.0), u) * rim * 0.58;
        col += pal(0.96, u) * tip * (0.78 + 0.32 * uDrumPulse(u) + 0.22 * uGlow(u));
        col += pal(clamp(hue + 0.32, 0.0, 1.0), u) * clamp(dot(n, rimL), 0.0, 1.0) * 0.20;
    } else if (hitGround) {
        col = shadeLSystemTreeGround(ro + rd * tGround, rd, u);
    }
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
    float rotA = uCameraPhase(u) * 0.12 + uAudioMid(u) * 0.15;
    p.xy = rot(p.xy, rotA);
    for (int i = 0; i < 8; i++) {
        p = abs(p);
        if (p.x < p.y) p.xy = p.yx;
        if (p.x < p.z) p.xz = p.zx;
        if (p.y < p.z) p.yz = p.zy;
        float3 n1 = safeNormalize(float3(1.0, -1.0, 0.0), float3(1.0, 0.0, 0.0));
        float3 n2 = safeNormalize(float3(1.0, 0.0, -1.0), float3(1.0, 0.0, 0.0));
        p -= 2.0 * min(0.0, dot(p, n1)) * n1;
        p -= 2.0 * min(0.0, dot(p, n2)) * n2;
        p.xy = rot(p.xy, 0.18 + uTwist(u) * 0.08);
        float sc = 1.85;
        p = p * sc - (sc - 1.0) * float3(0.85, 0.65, 0.45);
        scale *= sc;
        float orbit = length(p) / scale;
        float crease = min(abs(p.x), min(abs(p.y), abs(p.z))) / scale;
        trap = min(trap, orbit + crease * 0.65);
    }
    float d = (length(p) - 0.55) / scale;
    // Bound the jewel so the march stays stable.
    return max(d, (length(p) - 1.4) / scale);
}

float3 tetraNormalIFS(float3 p, constant SceneUniforms &u) {
    float e = 0.002;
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
    float sides = 6.0 + floor(uFold(u) * 4.0);
    float sector = 6.2831853 / max(sides, 4.0);
    float ang = atan2(rd.y, rd.x);
    float folded = abs(fmod(ang + 3.14159265, sector) - sector * 0.5);
    float radial = length(rd.xy);
    rd = safeNormalize(float3(cos(folded) * radial, sin(folded) * radial, rd.z), rd);
    rd.xy = rot(rd.xy, uTwist(u) * 0.4 + uCameraPhase(u) * 0.05);
    float t = 0.02;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 80; i++) {
        p = ro + rd * t;
        float3 cell = p;
        cell.z = fract(cell.z / 3.2) * 3.2 - 1.6;
        float d = ifsDE(cell, u, trap);
        if (d < 0.0010 * (1.0 + t * 0.25)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.55, 0.0025, 0.16);
        if (t > 8.0) break;
    }
    float3 col = pal(0.12 + rd.y * 0.08, u) * 0.22;
    if (hit) {
        float3 cell = p;
        cell.z = fract(cell.z / 3.2) * 3.2 - 1.6;
        float3 n = tetraNormalIFS(cell, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.3, 0.75, -0.35), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 1.7);
        float ao = clamp(0.15 + 0.85 * smoothstep(0.003, 0.045, hitTrap), 0.15, 1.0);
        float edge = smoothstep(0.028, 0.004, hitTrap);
        float hue = fract(hitTrap * 9.0 + n.x * 0.38 + n.y * 0.27 + n.z * 0.18 + uPalettePhase(u) * 0.15);
        col = pal(hue, u) * (0.22 + 0.78 * ndl) * ao;
        col += pal(hue + 0.33, u) * edge * (0.7 + 0.25 * uGlow(u));
        col += pal(hue + 0.62, u) * fres * 0.55;
        col += pal(hue + 0.18, u) * (1.0 - ao) * 0.12;
    }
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

float mengerColumn(float3 p) {
    float scale = 1.0;
    float3 q = p;
    for (int i = 0; i < 3; i++) {
        q = abs(q);
        if (q.x < q.y) q.xy = q.yx;
        if (q.x < q.z) q.xz = q.zx;
        if (q.y < q.z) q.yz = q.zy;
        q = q * 3.0 - float3(2.0, 2.0, 2.0);
        if (q.z < -1.0) q.z += 2.0;
        scale *= 3.0;
    }
    float3 b = abs(q) - float3(1.0);
    return (length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0)) / scale;
}

float mengerDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float z = p.z;
    float bay = fract(z / 2.4) * 2.4 - 1.2;
    float breathe = 1.35 + 0.18 * uWarp(u) + 0.08 * sin(uCameraPhase(u) * 0.7);
    float3 sideP = float3(abs(p.x) - breathe, p.y, bay);
    float3 capP = float3(p.x, abs(p.y) - breathe, bay);
    sideP.xy = rot(sideP.xy, uTwist(u) * 0.25);
    capP.xy = rot(capP.xy, -uTwist(u) * 0.2);
    float sides = mengerColumn(sideP * 1.15) / 1.15;
    float caps = mengerColumn(capP * 1.15) / 1.15;
    float d = min(sides, caps);
    trap = d;
    return d;
}

float3 tetraNormalMenger(float3 p, constant SceneUniforms &u) {
    float e = 0.002;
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
    for (int i = 0; i < 72; i++) {
        p = ro + rd * t;
        float d = mengerDE(p, u, trap);
        float shaft = exp(-3.5 * length(float2(p.x, p.y - 0.2))) * 0.006;
        glowAcc += shaft;
        if (d < 0.0012 * (1.0 + t * 0.25)) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += clamp(d * 0.6, 0.004, 0.2);
        if (t > 14.0) break;
    }
    glowAcc = min(glowAcc, 0.22);
    float3 col = float3(0.012, 0.01, 0.016);
    if (hit) {
        float3 n = tetraNormalMenger(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.15, 0.55, 0.45), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        float rim = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.0);
        float alcove = smoothstep(0.08, 0.0, abs(hitTrap));
        col = pal(hitTrap * 1.4 + 0.12 + uPalettePhase(u) * 0.05, u) * (0.28 + 0.72 * ndl);
        col += pal(0.62, u) * alcove * (0.35 + 0.45 * uGlow(u));
        col += pal(0.85, u) * rim * 0.4;
        float rose = exp(-2.2 * length(float2(p.x, p.y))) * smoothstep(2.0, 8.0, p.z - ro.z);
        col += pal(0.75, u) * rose * (0.4 + 0.3 * uGlow(u));
    }
    col += pal(0.6, u) * glowAcc;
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

float3 ferroDirection(int i) {
    // 24 Fibonacci sphere directions.
    float fi = float(i) + 0.5;
    float y = 1.0 - 2.0 * fi / 24.0;
    float r = sqrt(max(1.0 - y * y, 0.0));
    float theta = 2.3999632 * fi;
    return float3(cos(theta) * r, y, sin(theta) * r);
}

float ferroSpikeAmp(constant SceneUniforms &u) {
    float drive = clamp(uFerroSpikes(u) * 0.82 + uDrumPulse(u) * 0.18, 0.0, 1.0);
    return mix(0.42, 0.95, drive);
}

float ferrofluidDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float3 q = p;
    q.xz = rot(q.xz, uCameraPhase(u) * 0.15);
    float r = length(q);
    float3 n = safeNormalize(q, float3(0.0, 1.0, 0.0));
    float spikes = 0.0;
    for (int i = 0; i < 24; i++) {
        float c = clamp(dot(n, ferroDirection(i)), -1.0, 1.0);
        float theta = acos(c);
        float tip = max(0.0, 1.0 - theta / 0.34);
        spikes = max(spikes, tip * tip);
    }
    float core = 0.62 + 0.28 * uFerroCore(u);
    float radius = core + ferroSpikeAmp(u) * spikes;
    trap = spikes;
    // Radial displacement is not Euclidean; Lipschitz scale keeps sharp tips from being skipped.
    return (r - radius) * 0.24;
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
    for (int i = 0; i < 110; i++) {
        p = ro + rd * t;
        float bound = length(p) - 2.5;
        if (bound > 0.05) {
            t += bound;
            if (t > 10.0) break;
            continue;
        }
        float d = ferrofluidDE(p, u, trap);
        if (d < 0.0008 * (1.0 + t * 0.25)) {
            hit = true;
            break;
        }
        t += clamp(d, 0.0015, 0.12);
        if (t > 10.0) break;
    }
    float pulse = clamp(uDrumPulse(u), 0.0, 1.0);
    float3 col = float3(0.018, 0.02, 0.03);
    if (hit) {
        float3 n = tetraNormalFerro(p, u);
        float3 key = safeNormalize(float3(0.42, 0.86, -0.28), float3(0.0, 1.0, 0.0));
        float3 fill = safeNormalize(float3(-0.55, 0.25, -0.45), float3(0.0, 1.0, 0.0));
        float3 halfV = safeNormalize(key - rd, float3(0.0, 1.0, 0.0));
        float ndl = clamp(dot(n, key), 0.0, 1.0);
        float fillN = clamp(dot(n, fill), 0.0, 1.0);
        float spec = pow(max(dot(n, halfV), 1e-5), 48.0);
        float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.1);
        float ridge = clamp(trap, 0.0, 1.0);
        float3 tint = pal(0.48 + ridge * 0.22 + pulse * 0.18, u);
        float3 metal = mix(float3(0.055, 0.06, 0.075), tint * 0.22, 0.35 + 0.45 * pulse) * (0.42 + 0.7 * ndl + 0.28 * fillN);
        col = metal;
        col += tint * fres * (0.95 + 0.85 * pulse);
        col += mix(tint, pal(0.78, u), 0.35) * spec * (0.42 + 0.7 * pulse + 0.25 * ridge);
        col += pal(0.82 + pulse * 0.1, u) * ridge * (0.38 + 0.85 * pulse);
        col += pal(0.35, u) * fillN * 0.16;
        col += pal(0.2 + pulse * 0.25, u) * uFerroCore(u) * (0.18 + 0.28 * pulse + 0.2 * (1.0 - ridge));
    }
    return sanitizeRGB(col);
}

// MARK: - Shockwave Cyber Terrain

int terrainOctavesForDistance(float dist) {
    if (dist < 10.0) return 4;
    if (dist < 24.0) return 3;
    return 2;
}

float terrainRidged(float2 xz, float t, int octaves) {
    float sum = 0.0;
    float amp = 0.54;
    float freq = 0.36;
    float norm = 0.0;
    float2 p = xz;
    int count = clamp(octaves, 2, 5);
    for (int i = 0; i < 5; i++) {
        if (i >= count) break;
        float n = noise(float3(p * freq, t * 0.035 + float(i) * 1.73));
        float ridge = 1.0 - abs(n * 2.0 - 1.0);
        ridge *= ridge;
        sum += ridge * amp;
        norm += amp;
        amp *= 0.50;
        freq *= 2.08;
        float rc = 0.8727;
        float rs = 0.4882;
        if (i == 1) { rc = 0.8253; rs = 0.5646; }
        else if (i == 2) { rc = 0.7712; rs = 0.6365; }
        else if (i == 3) { rc = 0.7115; rs = 0.7027; }
        else if (i == 4) { rc = 0.6448; rs = 0.7643; }
        p = rotCS(p, rc, rs);
    }
    return sum / max(norm, 1e-4);
}

float terrainPump(constant SceneUniforms &u) {
    float sub = clamp(uAudioSub(u), 0.0, 1.0);
    float bass = clamp(uAudioBass(u), 0.0, 1.0);
    float drum = clamp(uDrumPulse(u), 0.0, 1.0);
    float pump = 0.72 + 0.20 * sub + 0.26 * bass + 0.30 * drum;
    pump += 0.10 * clamp(uPulsate(u), 0.0, 1.0) * clamp(uModPulse(u), 0.0, 1.0);
    return pump;
}

float terrainHeightLOD(float2 xz, constant SceneUniforms &u, float dist) {
    float t = uCameraPhase(u);
    int octaves = terrainOctavesForDistance(dist);
    float mountains = terrainRidged(xz + float2(t * 0.04, -t * 0.03), t, octaves);
    float canyonField = terrainRidged(xz * 0.52 + float2(7.4, 3.1), t * 0.6, max(octaves - 1, 2));
    mountains -= 0.30 * (1.0 - canyonField) * (1.0 - canyonField);
    float terraces = floor(mountains * 8.0 + 0.0001) / 8.0;
    mountains = mix(mountains, terraces, 0.40);
    float h = max(mountains, 0.0) * 1.12 * terrainPump(u);

    float fly = uCameraPhase(u);
    float2 origin = float2(0.55 * sin(fly * 0.13), fly * 0.42);
    float r = length(xz - origin);
    float mid = clamp(uAudioMid(u), 0.0, 1.0);
    float high = clamp(uAudioHigh(u), 0.0, 1.0);
    float ripple = allShockwaves(r, u) * (0.18 + 0.42 * mid + 0.34 * high + 0.18 * clamp(uWarp(u), 0.0, 1.0));
    h += ripple;
    return h;
}

float terrainHeight(float2 xz, constant SceneUniforms &u) {
    return terrainHeightLOD(xz, u, 0.0);
}

float terrainMaxHeight(constant SceneUniforms &u) {
    return 1.12 * terrainPump(u) + 0.55;
}

float3 renderTerrain(float3 ro, float3 rd, constant SceneUniforms &u) {
    float3 sky = mix(float3(0.10, 0.14, 0.22), pal(0.62, u) * 0.38, smoothstep(-0.08, 0.28, rd.y));
    float horizon = exp(-14.0 * abs(rd.y));
    float3 horizonCol = sky + pal(0.72, u) * horizon * 0.55;
    if (rd.y > 0.34) {
        return sanitizeRGB(horizonCol);
    }

    float t = 0.08;
    float prevT = t;
    float trap = 0.0;
    float3 p = ro;
    bool hit = false;
    float maxH = terrainMaxHeight(u);
    for (int i = 0; i < 48; i++) {
        p = ro + rd * t;
        if (p.y > maxH && rd.y >= 0.0) {
            break;
        }
        if (p.y < terrainHeightLOD(p.xz, u, t)) {
            hit = true;
            break;
        }
        prevT = t;
        t += 0.08 + 0.05 * t;
        if (t > 42.0) break;
    }
    if (hit) {
        float t0 = prevT;
        float t1 = t;
        for (int b = 0; b < 3; b++) {
            float midT = 0.5 * (t0 + t1);
            float3 mp = ro + rd * midT;
            if (mp.y > terrainHeightLOD(mp.xz, u, midT)) t0 = midT; else t1 = midT;
        }
        t = t1;
        p = ro + rd * t;
        trap = terrainHeightLOD(p.xz, u, t);
    }
    float3 col = horizonCol;
    if (hit) {
        float2 g = p.xz;
        float grid = smoothstep(0.03, 0.0, abs(fract(g.x * 0.9) - 0.5) - 0.47)
            + smoothstep(0.03, 0.0, abs(fract(g.y * 0.9) - 0.5) - 0.47);
        float h0 = trap;
        float hx = terrainHeightLOD(g + float2(0.06, 0.0), u, t);
        float hz = terrainHeightLOD(g + float2(0.0, 0.06), u, t);
        float3 n = safeNormalize(float3(h0 - hx, 0.06, h0 - hz), float3(0.0, 1.0, 0.0));
        n.y = max(n.y, 0.2);
        n = safeNormalize(n, float3(0.0, 1.0, 0.0));
        float3 sun = safeNormalize(float3(0.28, 0.86, 0.22), float3(0.0, 1.0, 0.0));
        float ndl = clamp(dot(n, sun), 0.0, 1.0);
        float facing = clamp(dot(n, -rd), 0.0, 1.0);
        float rim = pow(max(1.0 - facing, 1e-5), 2.2) * smoothstep(0.35, 0.92, n.y + 0.15);
        float fly = uCameraPhase(u);
        float2 origin = float2(0.55 * sin(fly * 0.13), fly * 0.42);
        float wave = allShockwaves(length(g - origin), u);
        float hNorm = clamp((trap + 0.08) / 1.65, 0.0, 1.0);
        float hue = mix(0.02, 0.95, hNorm);
        float mid = clamp(uAudioMid(u), 0.0, 1.0);
        float high = clamp(uAudioHigh(u), 0.0, 1.0);
        float contour = abs(fract(trap * 7.5) - 0.5);
        float neon = smoothstep(0.085, 0.012, contour);
        float elevRing = 0.5 + 0.5 * sin(trap * 26.0 - uTime(u) * 2.4 - length(g) * 1.1);
        elevRing *= 0.12 + 0.50 * mid + 0.38 * high;
        float slope = clamp(1.0 - n.y, 0.0, 1.0);
        float lit = 0.34 + 0.46 * ndl + 0.16 * facing + 0.08 * slope;
        col = pal(hue, u) * lit;
        col += pal(mix(0.45, 0.98, hNorm), u) * neon * (0.42 + 0.32 * uGlow(u));
        col += pal(0.88, u) * elevRing * 0.32;
        col += pal(0.62, u) * grid * 0.28;
        col += pal(0.92, u) * wave * (0.55 + 0.45 * uDrumPulse(u) + 0.18 * mid);
        col += pal(0.97, u) * rim * (0.22 + 0.18 * hNorm);
        col = max(col, horizonCol * 0.55);
    }
    float fog = 1.0 - exp(-0.035 * t);
    col = mix(col, horizonCol, fog * 0.62);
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

float arenaBandEnergy(float sweep, constant SceneUniforms &u) {
    float x = clamp(sweep, 0.0, 1.0) * 4.0;
    float sub = clamp(uAudioSub(u), 0.0, 1.0);
    float bass = clamp(uAudioBass(u), 0.0, 1.0);
    float mid = clamp(uAudioMid(u), 0.0, 1.0);
    float high = clamp(uAudioHigh(u), 0.0, 1.0);
    float air = clamp(uAudioAir(u), 0.0, 1.0);
    if (x < 1.0) return mix(sub, bass, x);
    if (x < 2.0) return mix(bass, mid, x - 1.0);
    if (x < 3.0) return mix(mid, high, x - 2.0);
    return mix(high, air, x - 3.0);
}

float arenaSweep(float id, float pillars) {
    float u = (id + 0.5) / max(pillars, 1.0);
    // Mirror the spectrum so the ring reads as a symmetric circular analyzer.
    return u < 0.5 ? u * 2.0 : (1.0 - u) * 2.0;
}

float arenaPillarHeight(float id, float sweep, constant SceneUniforms &u, thread float &level) {
    level = arenaBandEnergy(sweep, u);
    float lowEnd = 1.0 - smoothstep(0.0, 0.42, sweep);
    float idle = 0.42 + 0.06 * sin(uCameraPhase(u) * 0.6 + id * 0.4);
    return idle + level * 3.6 + uDrumPulse(u) * lowEnd * 1.7;
}

float arenaDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float ringR = 5.0;
    float pillars = 20.0;
    float ang = atan2(p.z, p.x);
    float sector = 6.2831853 / pillars;
    float id = floor((ang + 3.14159265) / sector);
    float localAng = (id + 0.5) * sector - 3.14159265;
    float2 center = float2(cos(localAng), sin(localAng)) * ringR;
    float sweepBand = arenaSweep(id, pillars);
    float level = 0.0;
    float h = arenaPillarHeight(id, sweepBand, u, level);
    float2 dxy = p.xz - center;
    float radial = length(dxy) - 0.28;
    float height = abs(p.y - h * 0.5) - h * 0.5;
    float pillar = max(radial, height);

    float floorD = p.y;
    float d = min(pillar, floorD);
    trap = (pillar < floorD) ? sweepBand : -1.0;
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
        if (d < 0.0014 * (1.0 + t * 0.18)) {
            hit = true;
            break;
        }
        t += clamp(max(d, 0.0) * 0.7, 0.01, 0.4);
        if (t > 28.0) break;
    }
    float skyR = length(rd.xy);
    float3 sky = mix(pal(0.62, u) * 0.16, pal(0.18, u) * 0.28, smoothstep(-0.15, 0.55, rd.y));
    sky += pal(0.75, u) * exp(-10.0 * abs(rd.y + 0.02)) * 0.35;
    float stars = step(0.992, hash21(floor(rd.xy * 90.0 + rd.z * 17.0)));
    sky += float3(0.55, 0.62, 0.8) * stars * 0.45;
    float haze = exp(-1.6 * abs(rd.y)) * smoothstep(0.15, 0.8, skyR);
    sky += pal(0.45, u) * haze * 0.12;
    float3 col = sky;
    float radial = length((ro + rd * min(t, 16.0)).xz);
    float sweep = allShockwaves(radial * 0.45, u);
    if (hit) {
        float3 n = tetraNormalArena(p, u);
        float ndl = clamp(dot(n, safeNormalize(float3(0.2, 0.95, 0.15), float3(0.0, 1.0, 0.0))), 0.0, 1.0);
        if (trap < 0.0) {
            float rad = length(p.xz);
            float ang = atan2(p.z, p.x);
            float rings = smoothstep(0.045, 0.0, abs(fract(rad * 0.55) - 0.5) - 0.46);
            float spokes = smoothstep(0.035, 0.0, abs(fract((ang + 3.14159265) / 6.2831853 * 20.0) - 0.5) - 0.47);
            float tiles = smoothstep(0.04, 0.0, abs(fract(p.x * 0.85) - 0.5) - 0.47)
                + smoothstep(0.04, 0.0, abs(fract(p.z * 0.85) - 0.5) - 0.47);
            float sweepBand = arenaSweep(floor((ang + 3.14159265) / (6.2831853 / 20.0)), 20.0);
            float level = arenaBandEnergy(sweepBand, u);
            col = float3(0.015, 0.018, 0.028) * (0.4 + 0.3 * ndl);
            col += pal(sweepBand * 0.8, u) * rings * (0.35 + 0.4 * level);
            col += pal(sweepBand * 0.8 + 0.15, u) * spokes * 0.28;
            col += pal(0.55, u) * tiles * 0.12;
            col += pal(0.85, u) * sweep * (0.45 + uDrumPulse(u));
            // Glossy floor reflection of the pillar ring.
            float3 refl = reflect(rd, float3(0.0, 1.0, 0.0));
            float rt = 0.05;
            float rtrap = 0.0;
            bool rhit = false;
            float3 rp = p;
            for (int ri = 0; ri < 28; ri++) {
                rp = p + refl * rt;
                float rdD = arenaDE(rp, u, rtrap);
                if (rdD < 0.01 && rtrap >= 0.0) { rhit = true; break; }
                rt += clamp(max(rdD, 0.02), 0.03, 0.45);
                if (rt > 14.0) break;
            }
            if (rhit) {
                float rhue = clamp(rtrap, 0.0, 1.0) * 0.82;
                float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 1e-5), 2.0);
                col += pal(rhue, u) * (0.18 + 0.35 * fres);
            }
        } else {
            float sweepBand = clamp(trap, 0.0, 1.0);
            float level = arenaBandEnergy(sweepBand, u);
            float cap = smoothstep(0.55, 0.9, n.y);
            float hue = sweepBand * 0.82 + uPalettePhase(u) * 0.08;
            col = pal(hue, u) * (0.32 + 0.78 * ndl);
            col += pal(hue + 0.08, u) * (0.12 + 0.35 * level);
            col += pal(hue + 0.18, u) * cap * (0.7 + level * 0.55);
            col += pal(hue, u) * uDrumPulse(u) * (1.0 - sweepBand) * 0.35;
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
    float limb = 0.0;
    if (!hit) {
        // Closest approach halo when the ray misses the sphere.
        float3 closest = ro + rd * max(dot(-ro, rd), 0.0);
        limb = exp(-3.2 * max(length(closest) - 0.72, 0.0));
    }
    col += pal(0.18, u) * (corona + limb * 0.35) * (0.7 + 0.3 * uAudioBass(u));
    col += mix(float3(0.55, 0.28, 0.06), pal(0.22, u), 0.45) * limb * (0.55 + 0.25 * uDrumPulse(u));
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
    float fog = exp(-0.28 * z);
    col = mix(float3(0.01, 0.012, 0.02), col, fog);
    col += pal(0.65, u) * bars * wall * 0.25;
    col += pal(0.9, u) * uDrumPulse(u) * 0.08;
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
        float ang = fly * 0.16;
        ro = float3(sin(ang) * 3.9, 1.15, -cos(ang) * 3.9);
        ta = float3(0.0);
    } else if (scene == 1) {
        float ang = fly * 0.16;
        ro = float3(sin(ang) * 4.2, 0.12 * sin(fly * 0.23), -cos(ang) * 4.2);
        ta = float3(0.0, 0.0, 0.0);
    } else if (scene == 2) {
        float drift = 0.15 * uAudioMid(u);
        ro = float3(sin(fly * 0.2) * (2.2 + drift), cos(fly * 0.17) * 0.6, cos(fly * 0.2) * (2.2 + drift));
        ta = float3(0.0);
    } else if (scene == 3) {
        float z = 3.05 + fly * 0.42;
        ro = float3(0.0, 0.0, z);
        ta = float3(0.0, 0.0, z + 2.2);
    } else if (scene == 6) {
        float ang = fly * 0.28;
        ro = float3(sin(ang) * 2.4, 0.35 * sin(fly * 0.33), cos(ang) * 2.4);
        ta = float3(0.0);
    } else if (scene == 8) {
        float z = fly * 0.55;
        ro = float3(0.0, -0.35, z);
        ta = float3(0.0, 0.15, z + 4.0);
    } else if (scene == 10) {
        ro = float3(0.0, 0.35, -3.6);
        ta = float3(0.0);
    } else if (scene == 11) {
        float z = fly * 0.42;
        float sway = 0.55 * sin(fly * 0.13);
        float groundH = terrainHeight(float2(sway, z), u);
        float camY = max(2.65, groundH + 1.45 + 0.18 * clamp(uDrumPulse(u), 0.0, 1.0));
        ro = float3(sway, camY, z);
        ta = float3(sway * 0.35, camY - 0.72, z + 7.2);
    } else if (scene == 14) {
        float ang = fly * 0.11;
        ro = float3(sin(ang) * 12.0, 5.8 + 0.35 * sin(fly * 0.37), -cos(ang) * 12.0);
        ta = float3(0.0, 1.0, 0.0);
    } else if (scene == 16) {
        float ang = fly * 0.12;
        ro = float3(sin(ang) * 2.8, 0.2 * sin(fly * 0.2), cos(ang) * 2.8);
        ta = float3(0.0);
    } else if (scene == 19) {
        float3 focus = float3(0.0, 0.1, 0.0);
        float ang = fly * 0.14;
        ta = focus;
        ro = focus + float3(sin(ang) * 3.8, 0.04 * sin(fly * 0.21), -cos(ang) * 3.8);
    } else {
        ro = float3(sin(fly * 0.12) * 0.5, cos(fly * 0.1) * 0.4, -2.8 + 0.2 * sin(fly * 0.07));
        ta = float3(0.0, 0.0, 0.4);
    }
    float zoom = 1.35 - 0.25 * uPulsate(u) * uModPulse(u) * uAudioBass(u);
    if (scene == 0) zoom = 1.15;
    if (scene == 1) zoom = 1.55;
    if (scene == 3) zoom = 1.25;
    if (scene == 8) zoom = 1.05;
    if (scene == 10) zoom = 1.22;
    if (scene == 11) zoom = 1.15;
    if (scene == 14) zoom = 1.05;
    if (scene == 16) zoom = 1.22;
    if (scene == 19) zoom = 1.52;
    float2 sampleUV = uv;
    if (scene == 1) {
        float warp = clamp(uWarp(u), 0.0, 1.0);
        float sides = 4.0 + floor(warp * 4.0);
        float ang = atan2(sampleUV.y, sampleUV.x);
        float rad = length(sampleUV);
        float sector = 6.2831853 / max(sides, 4.0);
        float folded = abs(fmod(ang + 3.14159265, sector) - sector * 0.5);
        sampleUV = float2(cos(folded), sin(folded)) * rad;
    }
    float3 rd = cameraRay(sampleUV, ro, ta, zoom);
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
    if (scene == 19) return renderLSystemTree(ro, rd, u);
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
        float fade = smoothstep(0.0, 1.0, blend);
        col = mix(prev, col, fade);
    }
    col = sanitizeRGB(col);
    col = clamp(col, 0.0, 8.0);
    return float4(col, 1.0);
}
