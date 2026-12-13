@echo off
setlocal
rem Vodka-GTX maximum glare suppression: disables SSR + RT reflection passes
rem and clamps indoor specular/translucent GI probes.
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
