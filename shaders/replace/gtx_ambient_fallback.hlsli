#ifndef VODKA_GTX_AMBIENT_FALLBACK_HLSLI
#define VODKA_GTX_AMBIENT_FALLBACK_HLSLI

// Calibrated for VODKA GTX Fix (v0.7.5 + Vodka-GTX exposure-aware indoor GI + eye/SSS specular clamp).
// Applied AFTER heightfield roof/canopy tinting (hfTint) and BEFORE * expCur.y so closed
// rooms never blow out under auto-exposure and outdoor overhangs/vehicles stay detailed.
static const float GTX_AMBIENT_FLOOR     = 0.085;
static const float GTX_SKY_BOUNCE        = 0.560;
static const float GTX_SHADOW_GAMMA      = 1.280;
static const float GTX_CONTACT_DARKENING = 0.280;
static const float GTX_HIGHLIGHT_PROTECT = 0.860;
static const float GTX_SPEC_GLARE_BOOST  = 0.480;
static const float GTX_SPEC_GLARE_FLOOR  = 0.015;
static const float3 GTX_BOUNCE_TINT      = float3(1.176, 1.034, 0.849);

float3 EvalGtxIndirectBounce(float3 worldNormal, float3 skyColor, float3 groundColor, float ssao) {
    float up = saturate(worldNormal.z * 0.5f + 0.5f);
    float3 hemi = lerp(groundColor * 0.55f, skyColor, pow(max(up, 1e-4f), 1.0f / max(GTX_SHADOW_GAMMA, 0.25f)));
    float aoTerm = lerp(1.0f, saturate(ssao), GTX_CONTACT_DARKENING);
    float3 bounced = hemi * GTX_SKY_BOUNCE * GTX_BOUNCE_TINT;
    return max(bounced, skyColor * GTX_AMBIENT_FLOOR * GTX_BOUNCE_TINT) * aoTerm;
}

float EvalGtxShadowVisibility(float3 worldNormal, float3 toSunDir, float cascadeShadow) {
    float ndotl = saturate(dot(normalize(worldNormal), normalize(toSunDir)));
    float wrap = saturate((ndotl + 0.25f) / 1.25f);
    float softFactor = lerp(GTX_AMBIENT_FLOOR * 2.2f, 1.0f, pow(max(wrap, 1e-4f), GTX_SHADOW_GAMMA));
    return saturate(min(cascadeShadow, softFactor));
}

float3 LiftCrushedShadowLinear(float3 linearRgb, float3 bounceEstimate) {
    float3 safeRgb = max(linearRgb, 0.0f);
    float luma = dot(safeRgb, float3(0.2126f, 0.7152f, 0.0722f));
    float shadowRatio = saturate(1.0f - luma / max(GTX_HIGHLIGHT_PROTECT, 0.05f));
    float shadowWeight = shadowRatio * shadowRatio;
    return safeRgb + bounceEstimate * shadowWeight;
}

// Exposure-aware specular glare & eye/SSS socket clamp (Vodka-GTX PreserveGtxSpecularGlare + socket AO).
float3 EvalGtxProbeSpecular(
    float3 specRgb,
    float3 diffFinal,
    float aoScale,
    float bentDotN,
    float aoFinal,
    float expInv,
    bool isSecondaryLobe)
{
    float3 safeSpec = max(specRgb, 0.0f);
    float specPeak = max(safeSpec.r, max(safeSpec.g, safeSpec.b));
    if (specPeak <= 1e-6f) {
        return 0.0f;
    }
    float lumaDiff = dot(max(diffFinal, 0.0f), float3(0.2126f, 0.7152f, 0.0722f));
    float aoTerm = lerp(1.0f, saturate(aoFinal), GTX_CONTACT_DARKENING);
    float occ = saturate(aoScale) * aoTerm;
    if (isSecondaryLobe) {
        float socketOcc = saturate(bentDotN) * saturate(aoFinal);
        occ *= lerp(0.18f, 0.65f, socketOcc);
    }
    float lobeScale = isSecondaryLobe ? 0.58f : 1.0f;
    float ceiling = max(lumaDiff * GTX_SPEC_GLARE_BOOST * lobeScale, GTX_SPEC_GLARE_FLOOR * expInv * lobeScale) * aoTerm;
    return (safeSpec / (1.0f + specPeak / max(ceiling, 1e-6f))) * occ;
}

#endif // VODKA_GTX_AMBIENT_FALLBACK_HLSLI
