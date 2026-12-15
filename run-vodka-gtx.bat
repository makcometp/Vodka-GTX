@echo off
setlocal
set LARP_RT=gtx-miss
set LARP_GTX_REFLECTION_MODE=off
set LARP_GTX_VEHICLE_OPT=1
set LARP_GTX_AMBIENT_FLOOR=0.085
set LARP_GTX_SKY_BOUNCE=0.560
set LARP_GTX_SHADOW_GAMMA=1.280
set LARP_GTX_BOUNCE_WARMTH=0.420
set RUST_LOG=info,larp_gpu::rt=debug,larp_gpu::shader_replace=info

if not exist "vodka.exe" (
    echo [ERROR] Put run-vodka-gtx.bat next to vodka.exe inside dist\vodka-win64
    pause
    exit /b 1
)

echo Launching VODKA with LARP_RT=%LARP_RT% ...
vodka.exe %*
endlocal