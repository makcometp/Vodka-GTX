@echo off
setlocal
rem Vodka-GTX original unmitigated gtx-miss mode (for A/B comparison only).
set LARP_RT=gtx-miss
set LARP_GTX_REFLECTION_MODE=raw
if "%~1"=="" (
  if exist "%~dp0vodka-launcher.exe" (
    start "" "%~dp0vodka-launcher.exe"
    exit /b 0
  )
)
"%~dp0vodka.exe" %*
endlocal
