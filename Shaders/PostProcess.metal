#include "Common.metal"

float2 barrel(float2 uv, float k) {
    float2 c = uv * 2.0 - 1.0;
    float r2 = dot(c, c);
    c *= 1.0 + k * r2 + k * 0.4 * r2 * r2;
    return c * 0.5 + 0.5;
}

fragment float4 feedbackFragment(
    VertexOut in [[stage_in]],
    constant PostUniforms &u [[buffer(0)]],
    texture2d<float> sceneTex [[texture(0)]],
    texture2d<float> prevTex [[texture(1)]]
) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    float2 uv = in.uv;
    float4 scene = sceneTex.sample(s, uv);

    float2 c = uv - 0.5;
    float ang = u.feedbackRotate * 0.08 + u.onset * u.glitchTrigger * 0.04;
    c = rot(c, ang);
    float zoom = 1.0 - u.feedbackZoom * 0.04 - u.audioBass * 0.01;
    c *= zoom;
    float2 fuv = c + 0.5;
    float4 prev = prevTex.sample(s, fuv);

    float persist = clamp(u.feedback, 0.0, 0.95);
    float3 col = mix(scene.rgb, max(scene.rgb, prev.rgb * 0.98), persist);
    col = mix(col, scene.rgb + prev.rgb * persist * 0.65, persist * 0.5);
    return float4(col, 1.0);
}

fragment float4 postFragment(
    VertexOut in [[stage_in]],
    constant PostUniforms &u [[buffer(0)]],
    texture2d<float> srcTex [[texture(0)]]
) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    float2 uv = in.uv;
    float2 res = max(u.resolution, float2(1.0));

    // CRT curvature
    float2 cuv = barrel(uv, u.curvature * 0.35);
    if (cuv.x < 0.0 || cuv.x > 1.0 || cuv.y < 0.0 || cuv.y > 1.0) {
        return float4(0.0, 0.0, 0.0, 1.0);
    }

    // VHS tracking / sync tear
    float tearLine = hash11(floor(u.time * 12.0) + floor(cuv.y * 40.0));
    float tear = step(0.92 - u.vhsTear * 0.25, tearLine) * u.vhsTear;
    float jitter = (hash11(floor(u.time * 30.0) + cuv.y * 80.0) - 0.5) * u.tracking * 0.04;
    jitter += tear * (hash11(u.time * 9.0) - 0.5) * 0.12;
    cuv.x = fract(cuv.x + jitter);

    // Block displacement / datamosh
    float blockAmt = u.blockDisplace + u.datamosh * u.onset * u.glitchTrigger;
    if (blockAmt > 0.001) {
        float2 grid = float2(24.0, 14.0);
        float2 cell = floor(cuv * grid);
        float h = hash21(cell + floor(u.time * (2.0 + 10.0 * u.onset)));
        if (h > 1.0 - blockAmt * 0.55) {
            float2 shift = float2(hash21(cell + 2.1), hash21(cell + 7.7)) - 0.5;
            cuv += shift * 0.08 * blockAmt;
        }
    }

    // Chromatic aberration
    float2 fromC = cuv - 0.5;
    float ca = u.chromatic * (0.008 + 0.02 * u.onset * u.glitchTrigger);
    float r = srcTex.sample(s, cuv + fromC * ca).r;
    float g = srcTex.sample(s, cuv).g;
    float b = srcTex.sample(s, cuv - fromC * ca).b;
    float3 col = float3(r, g, b);

    // Cheap bloom
    if (u.bloom > 0.001) {
        float3 acc = float3(0.0);
        float2 px = 1.5 / res;
        acc += srcTex.sample(s, cuv + float2(px.x, 0)).rgb;
        acc += srcTex.sample(s, cuv - float2(px.x, 0)).rgb;
        acc += srcTex.sample(s, cuv + float2(0, px.y)).rgb;
        acc += srcTex.sample(s, cuv - float2(0, px.y)).rgb;
        acc += srcTex.sample(s, cuv + px).rgb;
        acc += srcTex.sample(s, cuv - px).rgb;
        acc /= 6.0;
        float3 bright = max(acc - 0.55, 0.0);
        col += bright * u.bloom * 1.4;
    }

    // Scanlines
    float scan = 0.5 + 0.5 * sin(cuv.y * res.y * 3.14159265);
    col *= 1.0 - u.scanlines * 0.35 * scan;

    // Bit crush + dither
    if (u.bitCrush > 0.001) {
        float levels = mix(64.0, 4.0, clamp(u.bitCrush, 0.0, 1.0));
        float3 crushed = floor(col * levels + 0.5) / levels;
        float dith = (hash21(cuv * res + u.time) - 0.5) * u.dither / levels;
        col = mix(col, crushed + dith, clamp(u.bitCrush + u.dither * 0.25, 0.0, 1.0));
    } else if (u.dither > 0.001) {
        col += (hash21(cuv * res) - 0.5) * u.dither * 0.04;
    }

    // Film grain
    float grain = (hash21(cuv * res + fract(u.time) * 100.0) - 0.5) * u.grain * 0.18;
    col += grain;

    // Vignette
    float vig = smoothstep(0.95, 0.25, length(fromC) * (1.1 + u.vignette));
    col *= mix(1.0, vig, u.vignette);

    col = clamp(col, 0.0, 1.0);
    return float4(col, 1.0);
}
