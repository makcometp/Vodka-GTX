@echo off
setlocal EnableExtensions
title Vodka-GTX v5.6 (vodka 0.9.1) - MAX FPS (Half Shadows + Turbo Skip + SSR-Only)
set "SCRIPT_DIR=%~dp0"
if "%SCRIPT_DIR:~-1%"=="\" set "SCRIPT_DIR=%SCRIPT_DIR:~0,-1%"
set "LAUNCH_WD=%SCRIPT_DIR%"
if not exist "%LAUNCH_WD%\vodka-launcher.exe" (
    if exist "%LAUNCH_WD%\target\release\vodka-launcher.exe" set "LAUNCH_WD=%LAUNCH_WD%\target\release"
    if exist "%LAUNCH_WD%\dist\vodka-win64\vodka-launcher.exe" set "LAUNCH_WD=%LAUNCH_WD%\dist\vodka-win64"
)
rem --- Minimal launcher: NO edits to settings.ini, launcher-config.json, or upscaler! ---
rem --- Note: LARP_DRAW_SCALE is NOT reduced so cars and people stay full-detail. ---
rem --- Note: Change SHADOW_MODE to full if odd-frame shadow flicker appears. ---
rem --- Note: Change REFLECTION_MODE to raw to restore full RT/sky reflection passes. ---
rem --- Note: LARP_GTX_SKIP_PTFX=0 keeps particles/decals clean (set 1 only to test extra FPS). ---
set "LARP_RT=gtx-miss"
set "LARP_GTX_TURBO=2"
set "LARP_GTX_TURBO_SKIP=1"
set "LARP_GTX_SHADOW_MODE=half"
set "LARP_GTX_REFLECTION_MODE=ssr-only"
set "LARP_PROMOTED_STAGE_CACHE=1"
set "LARP_HEAP_SCATTER=1"
set "LARP_GTX_SKIP_HEAVY=0"
set "LARP_GTX_SKIP_PTFX=0"
set "LARP_HEAT_HAZE=0"
set "LARP_DEPTH_OF_FIELD=0"
set "LARP_VIGNETTE=0"
set "LARP_DARK_EDGES=0"
set "LARP_AIM_VIGNETTE=0"
echo [Vodka-GTX v5.6 (vodka 0.9.1)] Mode: %LARP_RT% (MAX FPS: TURBO=2, TURBO_SKIP=1, SHADOW=half, REFL=ssr-only, PROMOTED_CACHE=1, HEAP_SCATTER=1, postfx off)
echo [Vodka-GTX v5.6 (vodka 0.9.1)] Touching settings.ini / upscaler: NO
echo [Vodka-GTX v5.6 (vodka 0.9.1)] Folder: %LAUNCH_WD%
if /i "%~1"=="--direct" goto launch_direct
if not exist "%LAUNCH_WD%\vodka-launcher.exe" goto launch_direct
start "" /D "%LAUNCH_WD%" "%LAUNCH_WD%\vodka-launcher.exe"
if errorlevel 1 (
    echo [ERROR] Failed to start vodka-launcher.exe
    pause
    exit /b 1
)
exit /b 0
:launch_direct
if not exist "%LAUNCH_WD%\vodka.exe" (
    echo [ERROR] Neither vodka-launcher.exe nor vodka.exe found in %LAUNCH_WD%
    pause
    exit /b 1
)
start "" /D "%LAUNCH_WD%" "%LAUNCH_WD%\vodka.exe"
if errorlevel 1 (
    echo [ERROR] Failed to start vodka.exe
    pause
    exit /b 1
)
exit /b 0
