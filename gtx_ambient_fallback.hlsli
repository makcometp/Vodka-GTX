#ifndef VODKA_GTX_AMBIENT_FALLBACK_HLSLI
#define VODKA_GTX_AMBIENT_FALLBACK_HLSLI

// Calibrated from VODKA GTX Fix simulator for IrradianceCache miss fallback
// Target shaders: b58eb3ca6ee46427 (GatherVBuffer_WithFar), f607780aa8e502d0 (ShadowTrace_WithFar)
static const float GTX_AMBIENT_FLOOR     = 0.085;
static const float GTX_SKY_BOUNCE        = 0.560;
static const float GTX_SHADOW_GAMMA      = 1.280;
static const float GTX_CONTACT_DARKENING = 0.280;
static const float GTX_HIGHLIGHT_PROTECT = 0.860;
static const float3 GTX_BOUNCE_TINT      = float3(1.176, 1.034, 0.849);

float3 EvalGtxIndirectBounce(float3 worldNormal, float3 skyColor, float3 groundColor, float ssao) {
    float up = saturate(worldNormal.y * 0.5 + 0.5);
    float3 hemi = lerp(groundColor * 0.55, skyColor, pow(up, 1.0 / max(GTX_SHADOW_GAMMA, 0.25)));
    float aoTerm = lerp(1.0, saturate(ssao), GTX_CONTACT_DARKENING);
    float3 bounced = hemi * GTX_SKY_BOUNCE * GTX_BOUNCE_TINT;
    return max(bounced, skyColor * GTX_AMBIENT_FLOOR * GTX_BOUNCE_TINT) * aoTerm;
}

float EvalGtxShadowVisibility(float3 worldNormal, float3 toSunDir, float cascadeShadow) {
    float ndotl = saturate(dot(normalize(worldNormal), normalize(toSunDir)));
    float wrap = saturate((ndotl + 0.25) / 1.25);
    float softFactor = lerp(GTX_AMBIENT_FLOOR * 2.2, 1.0, pow(wrap, GTX_SHADOW_GAMMA));
    return saturate(min(cascadeShadow, softFactor));
}

float3 LiftCrushedShadowLinear(float3 linearRgb, float3 bounceEstimate) {
    float luma = dot(linearRgb, float3(0.2126, 0.7152, 0.0722));
    float shadowWeight = pow(saturate(1.0 - luma / max(GTX_HIGHLIGHT_PROTECT, 0.05)), 2.0);
    return linearRgb + bounceEstimate * shadowWeight;
}

#endif // VODKA_GTX_AMBIENT_FALLBACK_HLSLI
