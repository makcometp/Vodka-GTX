VODKA v0.7.5 — GTX Lighting & Shadow Fix
========================================================
Source ref: https://github.com/skuza-oss/vodka (main)
Patch mode bundle: both

1. PREREQUISITES (Windows x64):
   - Rust (rustup, toolchain from rust-toolchain.toml)
   - Visual Studio Build Tools (C++ x64 workload + Windows 10/11 SDK with dxc.exe)
   - Node.js 24 + pnpm 11 + WebView2 (for vodka-launcher.exe)

2. BUILD COMMAND (run in PowerShell from repository root):
   .\scripts\build-release.ps1 -AllowDirty -SkipInstaller

   Why these flags:
   -AllowDirty     : VODKA v0.7.5 refuses to build uncommitted edits (and .git-less archives) without this flag.
   -SkipInstaller  : Builds portable dist\vodka-win64.zip without requiring NSIS.

   (Optional dedicated target dir: .\scripts\build-release.ps1 -AllowDirty -SkipInstaller -TargetDir C:\vodka-target)

3. RUN ON GTX:
   Extract dist\vodka-win64.zip outside the repo folder, copy run-vodka-gtx.bat
   next to vodka.exe, and launch run-vodka-gtx.bat (uses LARP_RT=gtx-miss).

4. PATCHED FILES INCLUDED:
   - crates/larp-gpu/src/lib.rs
   - crates/larp-gpu/src/rt.rs
   - crates/larp-gpu/src/draw.rs
   - crates/larp-gpu/src/pipeline.rs
   - crates/larp-gpu/src/shader_replace.rs
   - crates/larp-gpu/src/shader_cache.rs
   - crates/larp-hle/src/settings.rs
   - crates/larp-shader/src/lib.rs
   - crates/larp-shader/src/emit/mod.rs
   - crates/larp-shader/src/emit/rayquery.rs
   - crates/larp-shader/src/emit/intersect.rs
   - apps/larp/build.rs
   - scripts/build-release.ps1
   - shaders/replace/trace_shadow_rays.hlsli
   - shaders/replace/gtx_ambient_fallback.hlsli
   - shaders/replace/gtx/2dc364df5d3278b8.compute.hlsl
   - shaders/replace/gtx/940c2635dc1312f4.compute.hlsl
   - shaders/replace/gtx/f0c91b4d2578f5bf.compute.hlsl

5. GTX SHADER-REPLACE SIDECAR & OPTIMIZATIONS (built into shader-replace/gtx/):
   - Exposure-aware indoor GI & eye/SSS specular glare fixes (2dc364df, 940c2635, f0c91b4d)
   - Clean raster CSM shadows (no broken shadow_soft_shadows / world_height hacks)
   - Automatic skip of 26 RT reflection / sky-fallback compute shaders (LARP_GTX_REFLECTION_MODE=off, SSR kept)
   - High-poly vehicle & geometry optimization on GTX (vehicle_hd_count=1, lod_scale=0.65,
     small_cull_threshold=2.0, traffic_density=0.70, tessellation/fur/hair off; disable via LARP_GTX_VEHICLE_OPT=0)
   - 5 local-light shadow miss variants (002e93a6, 07c93bfb, 0e64f14f, 96ccb14e, dbdbf362)
   - 6 RaytraceVBuffer non-DXR no-op passes
