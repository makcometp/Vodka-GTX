#ifndef VODKA_GTX_AMBIENT_FALLBACK_HLSLI
#define VODKA_GTX_AMBIENT_FALLBACK_HLSLI

// Calibrated from Vodka-GTX 12064fe ("Working"): exposure-aware indoor GI + eye/SSS specular clamp.
// Applied AFTER heightfield roof/canopy tinting (hfTint) and BEFORE * expCur.y so closed
// rooms never blow out under auto-exposure and characters/balconies/vehicles stay readable.
static const float GTX_AMBIENT_FLOOR     = 0.032;
static const float GTX_SKY_BOUNCE        = 0.140;
static const float GTX_SHADOW_GAMMA      = 1.220;
static const float GTX_CONTACT_DARKENING = 0.580;
static const float GTX_HIGHLIGHT_PROTECT = 0.260;
static const float GTX_SPEC_GLARE_BOOST  = 0.320;
static const float GTX_SPEC_GLARE_FLOOR  = 0.008;
static const float3 GTX_BOUNCE_TINT      = float3(0.960, 1.015, 1.100);

float3 SanitizeGtxHdr(float3 v, float maxVal) {
    bool3 bad = isnan(v) | isinf(v);
    float3 clean = select(bad, 0.0f.xxx, v);
    return clamp(clean, 0.0f.xxx, maxVal.xxx);
}

float3 EvalGtxIndirectBounce(float3 worldNormal, float3 skyColor, float3 groundColor, float ssao) {
    float up = saturate(worldNormal.z * 0.5f + 0.5f);
    float3 safeSky = SanitizeGtxHdr(skyColor, 16.0f);
    float3 safeGnd = SanitizeGtxHdr(groundColor, 16.0f);
    float3 hemi = lerp(safeGnd * 0.55f, safeSky, pow(max(up, 1e-4f), 1.0f / max(GTX_SHADOW_GAMMA, 0.25f)));
    float aoTerm = lerp(1.0f, saturate(ssao), GTX_CONTACT_DARKENING);
    float3 bounced = hemi * GTX_SKY_BOUNCE * GTX_BOUNCE_TINT;
    return max(bounced, safeSky * GTX_AMBIENT_FLOOR * GTX_BOUNCE_TINT) * aoTerm;
}

float EvalGtxShadowVisibility(float3 worldNormal, float3 toSunDir, float cascadeShadow) {
    float nLen2 = dot(worldNormal, worldNormal);
    float lLen2 = dot(toSunDir, toSunDir);
    if (nLen2 <= 1e-8f || lLen2 <= 1e-8f) {
        return saturate(cascadeShadow);
    }
    float ndotl = saturate(dot(worldNormal * rsqrt(nLen2), toSunDir * rsqrt(lLen2)));
    float wrap = saturate((ndotl + 0.25f) / 1.25f);
    float softFactor = lerp(GTX_AMBIENT_FLOOR * 2.2f, 1.0f, pow(max(wrap, 1e-4f), GTX_SHADOW_GAMMA));
    return saturate(min(cascadeShadow, softFactor));
}

float3 LiftCrushedShadowLinear(float3 linearRgb, float3 bounceEstimate) {
    float3 safeRgb = SanitizeGtxHdr(linearRgb, 64.0f);
    float luma = dot(safeRgb, float3(0.2126f, 0.7152f, 0.0722f));
    float shadowRatio = saturate(1.0f - luma / max(GTX_HIGHLIGHT_PROTECT, 0.05f));
    float shadowWeight = shadowRatio * shadowRatio;
    // Preserve existing surface hue/saturation instead of flooding interiors with flat white-gray.
    float3 tint = (luma > 1e-4f) ? clamp(safeRgb / luma, 0.35f.xxx, 1.85f.xxx) : 1.0f.xxx;
    return safeRgb + SanitizeGtxHdr(bounceEstimate, 4.0f) * tint * shadowWeight;
}

// Exposure-aware specular glare & eye/SSS socket clamp (12064fe PreserveGtxSpecularGlare + socket AO).
float3 EvalGtxProbeSpecular(
    float3 specRgb,
    float3 diffFinal,
    float aoScale,
    float bentDotN,
    float aoFinal,
    float expInv,
    bool isSecondaryLobe)
{
    float3 safeSpec = SanitizeGtxHdr(specRgb, 65408.0f);
    float specPeak = max(safeSpec.r, max(safeSpec.g, safeSpec.b));
    if (specPeak <= 1e-6f) {
        return 0.0f;
    }
    float lumaDiff = dot(SanitizeGtxHdr(diffFinal, 65408.0f), float3(0.2126f, 0.7152f, 0.0722f));
    float aoTerm = lerp(1.0f, saturate(aoFinal), GTX_CONTACT_DARKENING);
    float occ = saturate(aoScale) * aoTerm;
    if (isSecondaryLobe) {
        float socketOcc = saturate(bentDotN) * saturate(aoFinal);
        occ *= lerp(0.14f, 0.48f, socketOcc);
    }
    float lobeScale = isSecondaryLobe ? 0.36f : 1.0f;
    float safeExpInv = (isnan(expInv) || isinf(expInv)) ? 0.0f : max(expInv, 0.0f);
    float ceiling = max(lumaDiff * GTX_SPEC_GLARE_BOOST * lobeScale, GTX_SPEC_GLARE_FLOOR * safeExpInv * lobeScale) * aoTerm;
    return SanitizeGtxHdr((safeSpec / (1.0f + specPeak / max(ceiling, 1e-6f))) * occ, 65408.0f);
}

#endif // VODKA_GTX_AMBIENT_FALLBACK_HLSLI
