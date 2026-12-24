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
    float ang = pFeedbackRotate(u) * 0.08 + pOnset(u) * pGlitchTrigger(u) * 0.04;
    c = rot(c, ang);
    float zoom = 1.0 - pFeedbackZoom(u) * 0.04 - pAudioBass(u) * 0.01;
    c *= zoom;
    float2 fuv = c + 0.5;
    float4 prev = prevTex.sample(s, fuv);

    float persist = clamp(pFeedback(u), 0.0, 0.92);
    float3 sceneSafe = sanitizeRGB(scene.rgb);
    float3 prevSafe = sanitizeRGB(prev.rgb);
    prevSafe = clamp(prevSafe, 0.0, 1.5);
    float3 decayed = prevSafe * (0.90 * persist);
    float3 col = mix(sceneSafe, max(sceneSafe, decayed), persist);
    col = sanitizeRGB(col);
    return float4(col, 1.0);
}

fragment float4 postFragment(
    VertexOut in [[stage_in]],
    constant PostUniforms &u [[buffer(0)]],
    texture2d<float> srcTex [[texture(0)]]
) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    float2 uv = in.uv;
    float2 res = max(pResolution(u), float2(1.0));

    // CRT curvature
    float2 cuv = barrel(uv, pCurvature(u) * 0.35);
    if (cuv.x < 0.0 || cuv.x > 1.0 || cuv.y < 0.0 || cuv.y > 1.0) {
        return float4(0.0, 0.0, 0.0, 1.0);
    }

    // VHS tracking / sync tear
    float tearLine = hash11(floor(pTime(u) * 12.0) + floor(cuv.y * 40.0));
    float tear = step(0.92 - pVhsTear(u) * 0.25, tearLine) * pVhsTear(u);
    float jitter = (hash11(floor(pTime(u) * 30.0) + cuv.y * 80.0) - 0.5) * pTracking(u) * 0.04;
    jitter += tear * (hash11(pTime(u) * 9.0) - 0.5) * 0.12;
    cuv.x = fract(cuv.x + jitter);

    // Block displacement / datamosh
    float blockAmt = pBlockDisplace(u) + pDatamosh(u) * pOnset(u) * pGlitchTrigger(u);
    if (blockAmt > 0.001) {
        float2 grid = float2(24.0, 14.0);
        float2 cell = floor(cuv * grid);
        float h = hash21(cell + floor(pTime(u) * (2.0 + 10.0 * pOnset(u))));
        if (h > 1.0 - blockAmt * 0.55) {
            float2 shift = float2(hash21(cell + 2.1), hash21(cell + 7.7)) - 0.5;
            cuv += shift * 0.08 * blockAmt;
        }
    }

    // Chromatic aberration
    float2 fromC = cuv - 0.5;
    float ca = pChromatic(u) * (0.008 + 0.02 * pOnset(u) * pGlitchTrigger(u));
    float3 sampleR = sanitizeRGB(srcTex.sample(s, cuv + fromC * ca).rgb);
    float3 sampleG = sanitizeRGB(srcTex.sample(s, cuv).rgb);
    float3 sampleB = sanitizeRGB(srcTex.sample(s, cuv - fromC * ca).rgb);
    float3 col = float3(sampleR.r, sampleG.g, sampleB.b);

    // Cheap bloom
    if (pBloom(u) > 0.001) {
        float3 acc = float3(0.0);
        float2 px = 1.5 / res;
        acc += srcTex.sample(s, cuv + float2(px.x, 0)).rgb;
        acc += srcTex.sample(s, cuv - float2(px.x, 0)).rgb;
        acc += srcTex.sample(s, cuv + float2(0, px.y)).rgb;
        acc += srcTex.sample(s, cuv - float2(0, px.y)).rgb;
        acc += srcTex.sample(s, cuv + px).rgb;
        acc += srcTex.sample(s, cuv - px).rgb;
        acc /= 6.0;
        float3 bright = max(acc - 0.62, 0.0);
        col += bright * pBloom(u) * 0.85;
    }

    // Filmic shoulder so highlights keep palette color instead of clipping to white.
    col = acesToneMap(col * 1.05);

    // Scanlines
    float scan = 0.5 + 0.5 * sin(cuv.y * res.y * 3.14159265);
    col *= 1.0 - pScanlines(u) * 0.35 * scan;

    // Bit crush + dither
    if (pBitCrush(u) > 0.001) {
        float levels = mix(64.0, 4.0, clamp(pBitCrush(u), 0.0, 1.0));
        float3 crushed = floor(col * levels + 0.5) / levels;
        float dith = (hash21(cuv * res + pTime(u)) - 0.5) * pDither(u) / levels;
        col = mix(col, crushed + dith, clamp(pBitCrush(u) + pDither(u) * 0.25, 0.0, 1.0));
    } else if (pDither(u) > 0.001) {
        col += (hash21(cuv * res) - 0.5) * pDither(u) * 0.04;
    }

    // Film grain
    float grain = (hash21(cuv * res + fract(pTime(u)) * 100.0) - 0.5) * pGrain(u) * 0.18;
    col += grain;

    // Vignette
    float vig = smoothstep(0.95, 0.25, length(fromC) * (1.1 + pVignette(u)));
    col *= mix(1.0, vig, pVignette(u));

    col = sanitizeRGB(col);
    col = clamp(col, 0.0, 1.0);
    return float4(col, 1.0);
}
