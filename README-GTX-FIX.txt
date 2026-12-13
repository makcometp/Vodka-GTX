VODKA v0.7.0 — GTX Lighting & Shadow Fix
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
   -AllowDirty     : VODKA v0.7.0 refuses to build uncommitted edits (and .git-less archives) without this flag.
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
