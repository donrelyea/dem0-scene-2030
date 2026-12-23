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
    float bass = u.audioBass * u.modPulse;
    float sub = u.audioSub;
    float twistAmt = u.twist + u.audioMid * 0.35;
    float radius = mix(0.18, 0.42, u.tubeRadius) * (1.0 + 0.25 * bass);
    int iters = 3 + int(u.fold * 3.0 + u.audioHigh * u.modWarp);

    float3 q = p;
    q.xz = rot(q.xz, u.time * 0.07 * (0.4 + u.cameraSpeed));
    trap = 1e5;

    float scale = 1.0;
    for (int i = 0; i < 6; i++) {
        if (i >= iters) break;
        q = abs(q) - float3(0.85, 0.55, 0.85) * (1.0 + 0.08 * sin(u.time * 0.4 + float(i)));
        q.xy = rot(q.xy, 0.55 + twistAmt * 0.4 + 0.15 * float(i));
        q.yz = rot(q.yz, 0.35 + u.warp * 0.5 + u.audioAir * 0.2);
        q *= 1.28;
        scale *= 1.28;
        trap = min(trap, length(q));
    }
    q /= scale;

    float torusR = 1.15 + 0.08 * sin(u.time * 0.3) + 0.12 * sub;
    float d1 = sdTorus(q, float2(torusR, radius));
    float3 q2 = q;
    q2.xy = rot(q2.xy, 1.5708);
    float d2 = sdTorus(q2, float2(torusR * 0.62, radius * 0.72));
    float d3 = sdTorus(q.yzx, float2(torusR * 0.38, radius * 0.5));
    float d = min(d1, min(d2, d3));
    // Nested inner manifold
    float inner = sdTorus(q * 1.7, float2(torusR * 0.9, radius * 0.35)) / 1.7;
    d = min(d, inner);
    return d;
}

float3 renderHilbert(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.0;
    float trap = 0.0;
    float glowAcc = 0.0;
    float hitTrap = 0.0;
    bool hit = false;
    float3 p = ro;
    for (int i = 0; i < 80; i++) {
        p = ro + rd * t;
        float d = hilbertTorusDE(p, u, trap);
        glowAcc += exp(-18.0 * abs(d)) * (0.012 + 0.02 * u.glow);
        if (d < 0.0015) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += max(d * 0.72, 0.004);
        if (t > 18.0) break;
    }
    float3 col = float3(0.01, 0.012, 0.02);
    if (hit) {
        float3 n = normalize(float3(
            hilbertTorusDE(p + float3(0.002, 0, 0), u, trap) - hilbertTorusDE(p - float3(0.002, 0, 0), u, trap),
            hilbertTorusDE(p + float3(0, 0.002, 0), u, trap) - hilbertTorusDE(p - float3(0, 0.002, 0), u, trap),
            hilbertTorusDE(p + float3(0, 0, 0.002), u, trap) - hilbertTorusDE(p - float3(0, 0, 0.002), u, trap)
        ));
        float ndl = clamp(dot(n, normalize(float3(0.4, 0.8, -0.3))), 0.0, 1.0);
        float fres = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 3.0);
        float3 base = pal(hitTrap * 0.15 + t * 0.04, u);
        col = base * (0.18 + 0.82 * ndl) + pal(hitTrap * 0.3 + 0.4, u) * fres * 0.8;
        col += pal(0.7, u) * u.glow * u.modGlow * (0.25 + u.audioBass);
    }
    col += pal(t * 0.08 + 0.2, u) * glowAcc * (0.6 + u.glow);
    float fog = 1.0 - exp(-0.045 * t);
    col = mix(col, pal(0.05, u) * 0.08, fog);
    return col;
}

// MARK: - Organic L-System

float lsystemDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    float sway = sin(u.time * 0.7) * 0.15 * (0.4 + u.audioMid);
    float breath = 1.0 + 0.12 * u.audioBass * u.modPulse + 0.05 * sin(u.time * 1.3);
    p.x += sway;
    p *= 1.0 / breath;
    p += 0.18 * float3(
        fbm(p * 1.4 + u.time * 0.1),
        fbm(p * 1.4 + 4.2),
        fbm(p * 1.4 + 8.1)
    ) * (0.35 + u.warp * u.modWarp);

    trap = 1e5;
    float d = 1e5;
    float3 a = float3(0.0, -1.4, 0.0);
    float3 dir = normalize(float3(0.05 * sin(u.time * 0.4), 1.0, 0.02));
    float len = 0.85;
    float rad = 0.09 * breath;
    int depth = 5 + int(u.fold * 2.0);

    // Iterated branching without recursion: stack-free 2^n walk via bit patterns.
    for (int i = 0; i < 32; i++) {
        int node = i;
        float3 pos = a;
        float3 heading = dir;
        float L = len;
        float R = rad;
        bool alive = true;
        for (int k = 0; k < 6; k++) {
            if (k >= depth) break;
            float3 nxt = pos + heading * L;
            float branch = sdCapsule(p, pos, nxt, R);
            d = min(d, branch);
            trap = min(trap, abs(branch) + 0.15 * float(k));
            pos = nxt;
            int bit = (node >> k) & 1;
            float ang = (bit == 0 ? 0.55 : -0.62) + 0.12 * sin(u.time + float(k) + u.audioHigh);
            heading = normalize(float3(
                heading.x * cos(ang) - heading.y * sin(ang) + 0.15 * float(bit) - 0.07,
                heading.y * cos(ang * 0.6) + 0.15,
                heading.z + sin(ang) * 0.55
            ));
            heading.xz = rot(heading.xz, 0.7 * float(k) + u.twist);
            L *= 0.68;
            R *= 0.72;
            if (L < 0.04) { alive = false; break; }
        }
        if (!alive && i > 8) break;
    }
    return d * breath;
}

float3 renderLSystem(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.0;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 72; i++) {
        p = ro + rd * t;
        float d = lsystemDE(p, u, trap);
        glowAcc += exp(-10.0 * max(d, 0.0)) * 0.02;
        if (d < 0.0018) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += max(d * 0.65, 0.006);
        if (t > 16.0) break;
    }
    float3 col = pal(0.02, u) * 0.04;
    if (hit) {
        float e = 0.003;
        float dummy;
        float3 n = normalize(float3(
            lsystemDE(p + float3(e, 0, 0), u, dummy) - lsystemDE(p - float3(e, 0, 0), u, dummy),
            lsystemDE(p + float3(0, e, 0), u, dummy) - lsystemDE(p - float3(0, e, 0), u, dummy),
            lsystemDE(p + float3(0, 0, e), u, dummy) - lsystemDE(p - float3(0, 0, e), u, dummy)
        ));
        float ndl = clamp(dot(n, normalize(float3(-0.3, 0.7, 0.4))), 0.0, 1.0);
        float sss = pow(clamp(dot(n, -rd) * 0.5 + 0.5, 0.0, 1.0), 2.0);
        float3 base = pal(hitTrap * 0.4 + p.y * 0.1, u);
        col = base * (0.2 + 0.7 * ndl) + pal(0.6, u) * sss * (0.4 + u.glow);
        col += pal(0.85, u) * u.audioBass * u.modGlow * 0.35;
    }
    col += pal(0.45 + t * 0.03, u) * glowAcc * (0.8 + u.glow * u.modGlow);
    col = mix(col, pal(0.1, u) * 0.05, 1.0 - exp(-0.06 * t));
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

float3 renderMandelbulb(float3 ro, float3 rd, constant SceneUniforms &u) {
    float power = clamp(u.power + (u.audioBass - 0.4) * 1.5 * u.modWarp, 4.0, 12.0);
    float t = 0.0;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 96; i++) {
        p = ro + rd * t;
        float d = mandelbulbDE(p, power, trap);
        glowAcc += exp(-12.0 * abs(d)) * 0.015;
        if (d < 0.0012) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += max(d * 0.85, 0.003);
        if (t > 12.0) break;
    }
    float3 col = float3(0.005, 0.006, 0.012);
    if (hit) {
        float e = 0.0015;
        float dummy;
        float3 n = normalize(float3(
            mandelbulbDE(p + float3(e, 0, 0), power, dummy) - mandelbulbDE(p - float3(e, 0, 0), power, dummy),
            mandelbulbDE(p + float3(0, e, 0), power, dummy) - mandelbulbDE(p - float3(0, e, 0), power, dummy),
            mandelbulbDE(p + float3(0, 0, e), power, dummy) - mandelbulbDE(p - float3(0, 0, e), power, dummy)
        ));
        float ndl = clamp(dot(n, normalize(float3(0.5, 0.7, -0.4))), 0.0, 1.0);
        float3 base = pal(hitTrap * 0.55 + 0.1 * u.onset, u);
        float fres = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.5);
        col = base * (0.15 + 0.85 * ndl) + pal(hitTrap + 0.3, u) * fres;
        col += pal(0.9, u) * u.glow * u.modGlow * 0.3;
    }
    col += pal(t * 0.1, u) * glowAcc * (0.5 + u.audioMid);
    return col;
}

// MARK: - Kaleidoscopic IFS

float ifsDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    trap = 1e5;
    float scale = 1.0;
    int mode = int(u.ifsMode + 0.5);
    float rotA = u.time * 0.15 * (0.5 + u.cameraSpeed) + u.audioMid * 0.4;
    p.xy = rot(p.xy, rotA);
    p.xz = rot(p.xz, rotA * 0.7);
    int iters = 6 + int(u.fold * 3.0);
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
        p.xy = rot(p.xy, 0.4 + u.twist * 0.5 + u.audioHigh * 0.2);
        p = p * 1.45 - float3(0.55, 0.35, 0.45) * (1.0 + 0.1 * u.audioBass * u.modPulse);
        scale *= 1.45;
        trap = min(trap, length(p) / scale);
    }
    float dBox = length(max(abs(p) - float3(0.35), 0.0)) / scale;
    float dEdge = min(min(abs(p.x), abs(p.y)), abs(p.z)) / scale;
    return min(dBox, dEdge + 0.01);
}

float3 renderIFS(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.0;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 80; i++) {
        p = ro + rd * t;
        float d = ifsDE(p, u, trap);
        glowAcc += exp(-22.0 * abs(d)) * 0.02;
        if (d < 0.0014) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += max(d * 0.7, 0.004);
        if (t > 14.0) break;
    }
    float3 col = pal(0.0, u) * 0.03;
    if (hit) {
        float e = 0.002;
        float dummy;
        float3 n = normalize(float3(
            ifsDE(p + float3(e, 0, 0), u, dummy) - ifsDE(p - float3(e, 0, 0), u, dummy),
            ifsDE(p + float3(0, e, 0), u, dummy) - ifsDE(p - float3(0, e, 0), u, dummy),
            ifsDE(p + float3(0, 0, e), u, dummy) - ifsDE(p - float3(0, 0, e), u, dummy)
        ));
        float ndl = clamp(dot(n, normalize(float3(0.2, 0.9, 0.3))), 0.0, 1.0);
        col = pal(hitTrap * 2.0, u) * (0.2 + 0.8 * ndl);
        col += pal(0.5, u) * pow(1.0 - ndl, 2.0) * (0.4 + u.glow);
    }
    col += pal(0.3 + glowAcc, u) * glowAcc * (1.0 + u.glow * u.modGlow);
    return col;
}

// MARK: - Apollonian / Kleinian

float apollonianDE(float3 p, constant SceneUniforms &u, thread float &trap) {
    trap = 1e5;
    float scale = 1.0;
    float pulse = 1.0 + 0.08 * u.audioBass * u.modPulse + 0.04 * sin(u.time);
    p *= pulse;
    p.xy = rot(p.xy, u.time * 0.05);
    int iters = 7 + int(u.fold * 2.0);
    for (int i = 0; i < 10; i++) {
        if (i >= iters) break;
        p = -1.0 + 2.0 * fract(0.5 * p + 0.5);
        float r2 = max(dot(p, p), 1e-4);
        float k = (1.15 + 0.1 * u.warp) / r2;
        p *= k;
        scale *= k;
        trap = min(trap, r2);
    }
    return 0.25 * abs(p.y) / max(scale, 1e-4);
}

float3 renderApollonian(float3 ro, float3 rd, constant SceneUniforms &u) {
    float t = 0.0;
    float trap = 0.0;
    float glowAcc = 0.0;
    float3 p = ro;
    bool hit = false;
    float hitTrap = 0.0;
    for (int i = 0; i < 90; i++) {
        p = ro + rd * t;
        float d = apollonianDE(p, u, trap);
        glowAcc += exp(-16.0 * abs(d)) * 0.012;
        if (d < 0.001) {
            hit = true;
            hitTrap = trap;
            break;
        }
        t += max(d * 0.8, 0.0035);
        if (t > 16.0) break;
    }
    float3 col = pal(0.08, u) * 0.04;
    if (hit) {
        float e = 0.0018;
        float dummy;
        float3 n = normalize(float3(
            apollonianDE(p + float3(e, 0, 0), u, dummy) - apollonianDE(p - float3(e, 0, 0), u, dummy),
            apollonianDE(p + float3(0, e, 0), u, dummy) - apollonianDE(p - float3(0, e, 0), u, dummy),
            apollonianDE(p + float3(0, 0, e), u, dummy) - apollonianDE(p - float3(0, 0, e), u, dummy)
        ));
        float ndl = clamp(dot(n, normalize(float3(-0.4, 0.6, 0.5))), 0.0, 1.0);
        col = pal(hitTrap * 0.8 + t * 0.02, u) * (0.18 + 0.82 * ndl);
        col += pal(0.75, u) * u.glow * 0.25;
    }
    float fog = 1.0 - exp(-0.07 * t);
    col += pal(t * 0.05, u) * glowAcc;
    col = mix(col, pal(0.15 + u.audioSub * 0.2, u) * 0.12, fog);
    return col;
}

// MARK: - Domain-warped plasma

float3 renderPlasma(float2 uv, constant SceneUniforms &u) {
    float t = u.time * (0.25 + u.cameraSpeed * 0.4 + u.audioBass * u.modCamera * 0.3);
    float2 p = uv * (2.4 + 0.4 * u.pulsate * u.audioBass);
    float warp = 0.6 + u.warp * u.modWarp;
    float2 q = p;
    q += warp * float2(
        fbm(float3(p * 1.3, t * 0.2)),
        fbm(float3(p * 1.3 + 5.2, t * 0.18))
    );
    q += 0.45 * float2(
        sin(q.y * 2.2 + t + u.audioMid),
        cos(q.x * 2.0 - t * 0.8)
    );
    float v = 0.0;
    v += sin(q.x * 3.1 + t);
    v += sin((q.y * 2.7 - t * 1.1));
    v += sin((q.x + q.y) * 2.4 + t * 0.7);
    v += sin(length(q) * 4.0 - t * 1.4 + u.audioHigh);
    v += 0.6 * fbm(float3(q * 1.8, t * 0.3));
    v += 0.25 * u.audioAir * sin(q.x * 18.0 + t * 4.0);
    float n = 0.5 + 0.5 * sin(v * 1.6);
    float3 col = pal(n + u.onset * 0.15, u);
    col += pal(n + 0.33, u) * u.glow * 0.15 * u.audioBass;
    return col;
}

fragment float4 sceneFragment(
    VertexOut in [[stage_in]],
    constant SceneUniforms &u [[buffer(0)]]
) {
    float2 res = max(u.resolution, float2(1.0));
    float2 uv = (in.uv * res - 0.5 * res) / res.y;
    int scene = int(u.sceneIndex + 0.5);
    float speed = u.cameraSpeed * (1.0 + u.modCamera * (u.audioBass * 0.8 + u.onset * 0.5));
    float fly = u.time * (0.35 + speed);

    float3 col = float3(0.0);
    if (scene == 5) {
        col = renderPlasma(uv, u);
    } else {
        float3 ro;
        float3 ta;
        if (scene == 0) {
            float ang = fly * 0.55;
            ro = float3(cos(ang) * 0.15, sin(fly * 0.3) * 0.12, sin(ang) * 0.15);
            ro += float3(0.0, 0.0, 0.0);
            // Fly inside nested tori along a looping path.
            ro = float3(sin(fly * 0.4) * 0.35, cos(fly * 0.27) * 0.22, fly * 0.15);
            ta = ro + float3(sin(fly * 0.4 + 0.4), cos(fly * 0.27 + 0.2) * 0.3, 1.0);
        } else if (scene == 1) {
            ro = float3(sin(fly * 0.25) * 0.8, -0.2 + sin(fly * 0.2) * 0.3, -2.4 + fract(fly * 0.05) * 0.4);
            ta = float3(0.0, 0.2, 0.0);
        } else if (scene == 2) {
            float drift = 0.15 * u.audioMid;
            ro = float3(sin(fly * 0.2) * (2.2 + drift), cos(fly * 0.17) * 0.6, cos(fly * 0.2) * (2.2 + drift));
            ta = float3(0.0);
        } else if (scene == 3) {
            ro = float3(sin(fly * 0.18) * 0.4, cos(fly * 0.14) * 0.3, -2.6 + sin(fly * 0.1) * 0.3);
            ta = float3(0.0);
        } else {
            ro = float3(sin(fly * 0.12) * 0.5, cos(fly * 0.1) * 0.4, -2.8 + 0.2 * sin(fly * 0.07));
            ta = float3(0.0, 0.0, 0.4);
        }
        float zoom = 1.35 - 0.25 * u.pulsate * u.modPulse * u.audioBass;
        float3 rd = cameraRay(uv, ro, ta, zoom);
        if (scene == 0) col = renderHilbert(ro, rd, u);
        else if (scene == 1) col = renderLSystem(ro, rd, u);
        else if (scene == 2) col = renderMandelbulb(ro, rd, u);
        else if (scene == 3) col = renderIFS(ro, rd, u);
        else col = renderApollonian(ro, rd, u);
    }

    col = clamp(col, 0.0, 8.0);
    return float4(col, 1.0);
}
