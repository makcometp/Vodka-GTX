@echo off
setlocal EnableExtensions
title Vodka-GTX Toggle FSR 2x Frame Generation

set "LAUNCHER_DIR="
for %%D in ("%~dp0" "F:\Vodka\" "C:\Vodka\" "D:\Vodka\" "E:\Vodka\") do (
    if not defined LAUNCHER_DIR if exist "%%~Dvodka-launcher.exe" set "LAUNCHER_DIR=%%~D"
    if not defined LAUNCHER_DIR if exist "%%~Dvodka.exe" set "LAUNCHER_DIR=%%~D"
)
if not defined LAUNCHER_DIR (
    echo [ERROR] Vodka folder not found! Put this .bat inside F:\Vodka\.
    pause
    exit /b 1
)
set "LAUNCH_WD=%LAUNCHER_DIR%"
if "%LAUNCH_WD:~-1%"=="\" set "LAUNCH_WD=%LAUNCH_WD:~0,-1%"

if not exist "%LAUNCH_WD%\fsr\amd_fidelityfx_framegeneration_dx12.dll" (
    echo [WARN] %LAUNCH_WD%\fsr\amd_fidelityfx_framegeneration_dx12.dll not found!
    echo Open vodka-launcher.exe -^> System -^> Get Runtimes to download AMD FidelityFX FSR first.
    echo.
)

set "INI_PATH="
for /f "delims=" %%I in ('dir /b /s "%LAUNCH_WD%\data\settings.ini" 2^>nul') do set "INI_PATH=%%I"
if not defined INI_PATH if exist "%LAUNCH_WD%\data\7952987A\settings.ini" set "INI_PATH=%LAUNCH_WD%\data\7952987A\settings.ini"
if not defined INI_PATH (
    echo [ERROR] settings.ini not found under %LAUNCH_WD%\data\
    pause
    exit /b 1
)

powershell -NoProfile -Command "$f=$env:INI_PATH;$txt=Get-Content -LiteralPath $f -Raw -Encoding UTF8;$isOn=($txt -match '(?m)^\s*frame_generation\s*=\s*2x\s*$');$newFg=if($isOn){'off'}else{'2x'};$m=@{'frame_generator'='fsr';'frame_generation'=$newFg};$lines=[System.Collections.Generic.List[string]]::new();if($txt){foreach($ln in ($txt -split '\r?\n')){$lines.Add($ln)}};$seen=@{};for($i=0;$i -lt $lines.Count;$i++){$t=$lines[$i].Trim();if($t -match '^([a-zA-Z0-9_]+)\s*='){$k=$matches[1];if($m.ContainsKey($k)){$lines[$i]=$k+' = '+$m[$k];$seen[$k]=$true}}};foreach($k in $m.Keys){if(-not $seen.ContainsKey($k)){$lines.Add($k+' = '+$m[$k])}};[System.IO.File]::WriteAllText($f,($lines -join [Environment]::NewLine)+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)));if($isOn){Write-Host '[OK] FSR Frame Generation turned OFF'}else{Write-Host '[OK] FSR Frame Generation set to 2x (15 fps base -> ~30 fps!)'}"
pause
exit /b 0
