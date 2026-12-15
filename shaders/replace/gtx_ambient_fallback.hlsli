#ifndef VODKA_GTX_AMBIENT_FALLBACK_HLSLI
#define VODKA_GTX_AMBIENT_FALLBACK_HLSLI

// Calibrated for VODKA GTX (non-DXR gtx-miss) GI & shadow fallback (v5).
// Applied AFTER heightfield roof/canopy tinting (hfTint) and BEFORE `* expCur.y`
// so outdoor overhangs/vehicles never crush to (1,1,1) black, closed interiors
// never blow out under auto-exposure, and specular glare ("bliki") stays intact.
static const float GTX_AMBIENT_FLOOR     = 0.140;
static const float GTX_SKY_BOUNCE        = 0.440;
static const float GTX_SHADOW_GAMMA      = 1.250;
static const float GTX_CONTACT_DARKENING = 0.480;
static const float GTX_HIGHLIGHT_PROTECT = 0.380;
static const float GTX_SPEC_GLARE_BOOST  = 0.400;
static const float GTX_SPEC_GLARE_FLOOR  = 0.015;
static const float3 GTX_BOUNCE_TINT      = float3(1.060, 1.020, 0.940);

float3 EvalGtxIndirectBounce(float3 worldNormal, float3 skyColor, float3 groundColor, float ssao) {
    // World-space Z is up in the title's coordinate system.
    float up = saturate(worldNormal.z * 0.5 + 0.5);
    float3 hemi = lerp(groundColor * 0.55, skyColor, pow(max(up, 1e-4), 1.0 / max(GTX_SHADOW_GAMMA, 0.25)));
    float aoTerm = lerp(1.0, saturate(ssao), GTX_CONTACT_DARKENING);
    float3 bounced = hemi * GTX_SKY_BOUNCE * GTX_BOUNCE_TINT;
    return max(bounced, skyColor * GTX_AMBIENT_FLOOR * GTX_BOUNCE_TINT) * aoTerm;
}

float EvalGtxShadowVisibility(float3 worldNormal, float3 toSunDir, float cascadeShadow) {
    float ndotl = saturate(dot(normalize(worldNormal), normalize(toSunDir)));
    float wrap = saturate((ndotl + 0.25) / 1.25);
    float softFactor = lerp(GTX_AMBIENT_FLOOR * 2.2, 1.0, pow(max(wrap, 1e-4), GTX_SHADOW_GAMMA));
    return saturate(min(cascadeShadow, softFactor));
}

float3 LiftCrushedShadowLinear(float3 linearRgb, float3 bounceEstimate) {
    float3 safeRgb = max(linearRgb, 0.0);
    float luma = dot(safeRgb, float3(0.2126, 0.7152, 0.0722));
    float shadowRatio = saturate(1.0 - luma / max(GTX_HIGHLIGHT_PROTECT, 0.05));
    float shadowWeight = shadowRatio * shadowRatio;
    return safeRgb + bounceEstimate * shadowWeight;
}

float3 PreserveGtxSpecularGlare(float3 specRgb, float3 diffFinal, float ssao, float expInv) {
    float3 safeSpec = max(specRgb, 0.0);
    float lumaDiff = dot(max(diffFinal, 0.0), float3(0.2126, 0.7152, 0.0722));
    float aoScale = lerp(1.0, saturate(ssao), GTX_CONTACT_DARKENING);
    float ceiling = max(lumaDiff * GTX_SPEC_GLARE_BOOST, GTX_SPEC_GLARE_FLOOR * expInv) * aoScale;
    float specPeak = max(safeSpec.r, max(safeSpec.g, safeSpec.b));
    return safeSpec / (1.0 + specPeak / max(ceiling, 1e-6));
}

#endif // VODKA_GTX_AMBIENT_FALLBACK_HLSLI
