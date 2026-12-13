@echo off
setlocal
rem Vodka-GTX SSR-only reflections + clamped indoor GI probes (same as recommended default).
rem Skips all 4 CS_DeferredFallback_* + 16 RT V-buffer reflection shaders.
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
