@echo off
setlocal EnableExtensions
title Vodka-GTX v5.6 (vodka 0.9.1) - Ultra FPS (Full Fixed Shadows + Heavy Skip + PostFX Off)
set "SCRIPT_DIR=%~dp0"
if "%SCRIPT_DIR:~-1%"=="\" set "SCRIPT_DIR=%SCRIPT_DIR:~0,-1%"
set "LAUNCH_WD=%SCRIPT_DIR%"
if not exist "%LAUNCH_WD%\vodka-launcher.exe" (
    if exist "%LAUNCH_WD%\target\release\vodka-launcher.exe" set "LAUNCH_WD=%LAUNCH_WD%\target\release"
    if exist "%LAUNCH_WD%\dist\vodka-win64\vodka-launcher.exe" set "LAUNCH_WD=%LAUNCH_WD%\dist\vodka-win64"
)
rem --- Minimal launcher: NO edits to settings.ini, launcher-config.json, or upscaler! ---
rem --- Optional extra FPS (may flicker shadows): set LARP_GTX_SHADOW_MODE=half or skip ---
set "LARP_RT=gtx-miss"
set "LARP_GTX_TURBO=2"
set "LARP_GTX_SHADOW_MODE=full"
set "LARP_GTX_SKIP_HEAVY=0"
set "LARP_HEAT_HAZE=0"
set "LARP_DEPTH_OF_FIELD=0"
set "LARP_VIGNETTE=0"
set "LARP_DARK_EDGES=0"
set "LARP_AIM_VIGNETTE=0"
echo [Vodka-GTX v5.6 (vodka 0.9.1)] Mode: %LARP_RT% (TURBO=2, SHADOW_MODE=full, SKIP_HEAVY=0, postfx off, all shadow UAVs active)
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
