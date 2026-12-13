@echo off
setlocal
rem Vodka-GTX RECOMMENDED crash-free mode for GTX 1660 / non-DXR GPUs.
rem Uses stable gtx-miss + SSR-only reflections + clamped specular/translucent GI probes
rem + shadowed IrradianceCache_ShadowTrace (no indoor glare/bloom, no TDR crashes).
set LARP_RT=gtx-miss
set LARP_GTX_REFLECTION_MODE=ssr-only
if "%~1"=="" (
  if exist "%~dp0vodka-launcher.exe" (
    start "" "%~dp0vodka-launcher.exe"
    exit /b 0
  )
)
"%~dp0vodka.exe" %*
endlocal
