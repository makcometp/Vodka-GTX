@echo off
setlocal
rem Vodka-GTX RECOMMENDED mode for GTX 1660 / non-DXR GPUs.
rem Uses raster cascade + screen-space shadows, lifted GI shadow bounce,
rem clean raster cubemap reflections (no corrupted alpha/RT reflection noise),
rem water SSR and preserved specular highlights/glare (no TDR crashes).
set LARP_RT=gtx-miss
set LARP_GTX_REFLECTION_MODE=off
if "%~1"=="" (
  if exist "%~dp0vodka-launcher.exe" (
    start "" "%~dp0vodka-launcher.exe"
    exit /b 0
  )
)
"%~dp0vodka.exe" %*
endlocal
