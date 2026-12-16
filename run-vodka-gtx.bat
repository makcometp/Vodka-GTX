@echo off
setlocal
cd /d "%~dp0"

set LARP_RT=gtx-miss
set LARP_GTX_REFLECTION_MODE=off
set LARP_GTX_VEHICLE_OPT=1
set RUST_LOG=info,larp_gpu::rt=debug,larp_gpu::shader_replace=info

if not exist "vodka-launcher.exe" (
    echo [ERROR] Put run-vodka-gtx.bat next to vodka-launcher.exe inside dist\vodka-win64
    pause
    exit /b 1
)

echo Launching VODKA Launcher with GTX compatibility settings...
start "" "%~dp0vodka-launcher.exe" %*
endlocal
