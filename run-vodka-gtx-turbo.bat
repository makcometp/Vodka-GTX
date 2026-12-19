@echo off
setlocal EnableExtensions
title Vodka-GTX v3.2 (Vodka 0.8.1) - Safe Turbo + 5GB VRAM

set "SCRIPT_DIR=%~dp0"
if "%SCRIPT_DIR:~-1%"=="\" set "SCRIPT_DIR=%SCRIPT_DIR:~0,-1%"
set "LAUNCH_WD=%SCRIPT_DIR%"

if not exist "%LAUNCH_WD%\vodka-launcher.exe" (
    if exist "%LAUNCH_WD%\target\release\vodka-launcher.exe" set "LAUNCH_WD=%LAUNCH_WD%\target\release"
    if exist "%LAUNCH_WD%\dist\vodka-win64\vodka-launcher.exe" set "LAUNCH_WD=%LAUNCH_WD%\dist\vodka-win64"
)

rem --- GTX-miss + safe cloud/DoF sidecars + v2.0 CPU caching (no unsafe RT pass skipping) ---
rem --- No settings.ini, launcher-config.json, resolution or FSR edits! ---
set "LARP_RT=gtx-miss"
if not defined LARP_GTX_TURBO set "LARP_GTX_TURBO=1"
set "LARP_GTX_TURBO_SKIP=0"
set "LARP_GTX_OCCLUDE_ROOFS=0"
set "LARP_DROP_UNBUILT_RT=1"
set "LARP_PROMOTED_STAGE_CACHE=1"
set "LARP_ALIAS_SHARE=1"
set "LARP_TEXTURE_AT_CACHE=1"
set "LARP_SUBMIT_AHEAD=1"
set "LARP_OPT_RELEASE_HELD=1"
set "LARP_RECORD_PRIORITY=1"

rem --- 5 GB VRAM optimization profile (safe, zero shader breakage) ---
set "LARP_CARD_BUDGET_MB=4800"
set "LARP_KEPT_MIPS_MB=48"
set "LARP_TEX_BLOCK_MB=16"
set "LARP_CARD_HEAP_MB=32"
set "LARP_COPY_SLAB_BUDGET=1"
set "LARP_COPY_ADMIT_RESERVE_MB=768"
set "LARP_IDLE_INDIRECT_CAP_MB=8"

echo [Vodka-GTX v3.2 (Vodka 0.8.1) - Safe Turbo + 5GB VRAM] Mode: %LARP_RT% (VRAM 5GB cap: %LARP_CARD_BUDGET_MB% MiB)
echo [Vodka-GTX] Folder: %LAUNCH_WD%
echo [Vodka-GTX] Touching settings.ini / FSR: NO

if /i "%~1"=="--direct" goto launch_direct
if not exist "%LAUNCH_WD%\vodka-launcher.exe" goto launch_direct

echo [Vodka-GTX] Starting: %LAUNCH_WD%\vodka-launcher.exe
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
echo [Vodka-GTX] Starting: %LAUNCH_WD%\vodka.exe
start "" /D "%LAUNCH_WD%" "%LAUNCH_WD%\vodka.exe"
if errorlevel 1 (
    echo [ERROR] Failed to start vodka.exe
    pause
    exit /b 1
)
exit /b 0
