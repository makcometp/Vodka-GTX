cargo build --release -p larp

Vodka-GTX v5.6 (skuza/vodka v0.9.1, commit b97d1a94dc5a3dd8f063efb51b03c734fbf9af59)
================================================================================

Changes from v5.5 -> v5.6 (based on real GTX 1660 SUPER log + v0.9.1 code audit):
1. crates/larp-gpu/src/ownedslab.rs:
   - Fixed inverted idle copy-slab sweep under VRAM pressure.
   - Previously gtx_miss used (4_000 ms, 120 frames) when f.used >= f.target(),
     which was 2x SLOWER than upstream v0.9.1 (2_000 ms, 60 frames).
   - Now uses (2_000 ms, 60 frames) when over target and (6_000 ms, 180 frames)
     within 128 MiB of target.
2. launcher/src-tauri/src/process/environment.rs:
   - Added forwarding for LARP_GTX_SKIP_PTFX, LARP_COPY_SLAB_REUSE,
     LARP_COPY_SLAB_BINS, LARP_UPLOAD_TAILS, LARP_STRIPED_SWEEP,
     LARP_INDIRECT_ADAPTIVE_SPLIT, LARP_ASYNC_CLOSE, and LARP_BURY_LAG.
3. crates/larp-gpu/src/rt.rs & crates/larp-gpu/src/pipeline/manifest.rs:
   - Updated gtx_skip_heavy_active() documentation to reflect LARP_GTX_SKIP_PTFX=1
     (LARP_GTX_SKIP_HEAVY=1 intentionally leaves particle/decal compute enabled).
   - Added LARP_BURY_LAG to RUNTIME_ONLY in manifest.rs.
4. run-vodka-gtx-maxfps.bat:
   - Enabled LARP_GTX_TURBO_SKIP=1, LARP_GTX_SHADOW_MODE=half,
     LARP_GTX_REFLECTION_MODE=ssr-only, LARP_PROMOTED_STAGE_CACHE=1, and
     LARP_HEAP_SCATTER=1 (no changes to settings.ini, launcher-config.json,
     optimize-gtx-settings.bat, or upscaler settings).
   - LARP_GTX_SKIP_PTFX stays 0 by default so particles/decals stay intact.
   - Disabled/unsafe flags (LARP_F16_NATIVE, LARP_PIXEL_WAVE_SKIP,
     LARP_TEXTURE_ASYNC_UPLOAD) remain strictly OFF.

Build (Windows):
  cargo build --release -p larp
  (If rebuilding the launcher too: rebuild vodka-launcher.exe so environment.rs
   forwards LARP_GTX_SKIP_PTFX and the added LARP_* flags.)

Notes on 6 GB VRAM cards (e.g. GTX 1660 SUPER):
  Close background apps before launching so free system RAM stays well above 2 GB.
  In tested logs, VRAM exceeded budget (~5.2-5.6 GB vs 4.9 GB budget) while RAM
  dropped under 1.2 GB free, causing WDDM paging stalls.
