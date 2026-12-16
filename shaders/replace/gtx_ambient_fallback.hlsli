#ifndef VODKA_GTX_AMBIENT_FALLBACK_HLSLI
#define VODKA_GTX_AMBIENT_FALLBACK_HLSLI

// Calibrated for VODKA GTX — Original Vodka-GTX Lighting & Depth + Normal PS5 Shadows (v4).
// Applied in pre-exposed space (AFTER * hfTint * expCur.y) so outdoor sun shadows are not
// crushed to pitch black by small daytime expCur.y (~0.02), while keeping sunlit surfaces,
// direct lighting, reflections, and auto-exposure 100% identical to original Vodka-GTX.

static const float GTX_AMBIENT_FLOOR     = 0.022;
static const float GTX_SKY_BOUNCE        = 0.105;
static const float GTX_GROUND_BOUNCE     = 0.055;
static const float GTX_SHADOW_GAMMA      = 1.250;
static const float GTX_CONTACT_DARKENING = 0.720;
static const float GTX_HIGHLIGHT_PROTECT = 0.240;
static const float GTX_SPEC_GLARE_BOOST  = 0.420;
static const float GTX_SPEC_GLARE_FLOOR  = 0.006;

static const float3 GTX_SKY_TINT         = float3(0.84, 0.95, 1.16);
static const float3 GTX_BOUNCE_TINT      = float3(1.12, 1.02, 0.88);

float3 EvalGtxIndirectBounce(float3 worldNormal, float3 skyColor, float3 groundColor, float ssao) {
    float up = saturate(worldNormal.z * 0.5f + 0.5f);
    float3 skyFill    = skyColor * GTX_SKY_BOUNCE * GTX_SKY_TINT;
    float3 groundFill = groundColor * GTX_GROUND_BOUNCE * GTX_BOUNCE_TINT;
    float3 hemi       = lerp(groundFill, skyFill, pow(max(up, 1e-4f), 1.0f / max(GTX_SHADOW_GAMMA, 0.25f)));
    float  aoTerm     = lerp(1.0f, saturate(ssao), GTX_CONTACT_DARKENING);
    float3 floorFill  = skyColor * GTX_AMBIENT_FLOOR * lerp(GTX_BOUNCE_TINT, GTX_SKY_TINT, up);
    return max(hemi, floorFill) * aoTerm;
}

float EvalGtxShadowVisibility(float3 worldNormal, float3 toSunDir, float cascadeShadow) {
    float ndotl = saturate(dot(normalize(worldNormal), normalize(toSunDir)));
    float wrap = saturate((ndotl + 0.25f) / 1.25f);
    float softFactor = lerp(GTX_AMBIENT_FLOOR * 2.2f, 1.0f, pow(max(wrap, 1e-4f), GTX_SHADOW_GAMMA));
    return saturate(min(cascadeShadow, softFactor));
}

float3 LiftCrushedShadowLinear(float3 preExposedRgb, float3 bounceEstimate) {
    float3 safeRgb = max(preExposedRgb, 0.0f);
    float luma = dot(safeRgb, float3(0.2126f, 0.7152f, 0.0722f));
    float shadowRatio = saturate(1.0f - luma / max(GTX_HIGHLIGHT_PROTECT, 0.05f));
    float shadowWeight = shadowRatio * shadowRatio;
    return safeRgb + bounceEstimate * shadowWeight;
}

// Exposure-invariant probe specular clamp (both specRgb and diffFinal are in pre-exposed space).
float3 EvalGtxProbeSpecular(
    float3 specRgb,
    float3 diffFinal,
    float aoScale,
    float bentDotN,
    float aoFinal,
    bool noProbeFound,
    bool isSecondaryLobe)
{
    float3 safeSpec = max(specRgb, 0.0f);
    float specPeak = max(safeSpec.r, max(safeSpec.g, safeSpec.b));
    if (specPeak <= 1e-6f) {
        return 0.0f;
    }
    float lumaDiff = dot(max(diffFinal, 0.0f), float3(0.2126f, 0.7152f, 0.0722f));
    float aoTerm = lerp(1.0f, saturate(aoFinal), GTX_CONTACT_DARKENING);
    float occ = saturate(aoScale) * aoTerm * (noProbeFound ? 0.20f : 1.0f);
    if (isSecondaryLobe) {
        float socketOcc = saturate(bentDotN) * saturate(aoFinal);
        occ *= lerp(0.18f, 0.65f, socketOcc);
    }
    float lobeScale = isSecondaryLobe ? 0.58f : 1.0f;
    float ceiling = max(lumaDiff * GTX_SPEC_GLARE_BOOST * lobeScale, GTX_SPEC_GLARE_FLOOR * lobeScale) * aoTerm;
    return (safeSpec / (1.0f + specPeak / max(ceiling, 1e-6f))) * occ;
}

#endif // VODKA_GTX_AMBIENT_FALLBACK_HLSLI
