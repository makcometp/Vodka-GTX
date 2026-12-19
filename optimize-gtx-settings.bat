@echo off
setlocal EnableExtensions
title Vodka-GTX Safe Settings Optimizer (GTX 16xx / 6 GB VRAM)

rem Clean stripe-free profile: 640x360 -> 1280x720 FSR Performance, TAA=1, VRS=off, mipBias=0.0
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

set "CFG_PATH=%LAUNCH_WD%\launcher-config.json"
powershell -NoProfile -Command "$f=$env:CFG_PATH;if(-not (Test-Path -LiteralPath $f)){Write-Host '[INFO] launcher-config.json not found yet (open launcher once)';exit 0};$bak=$f+'.bak';if(-not (Test-Path -LiteralPath $bak)){Copy-Item -LiteralPath $f -Destination $bak -Force};$cfg=(Get-Content -LiteralPath $f -Raw -Encoding UTF8)|ConvertFrom-Json;if(-not $cfg.launch){$cfg|Add-Member -NotePropertyName launch -NotePropertyValue ([pscustomobject]@{})};$l=$cfg.launch;foreach($kv in @(@('console','series-s'),@('resolution','1280x720'),@('keptMipsMb',64),@('cardBudget',4300),@('mipBias',0.0),@('allowTearing',$true),@('vsync',$false),@('perfOverlay',$true))){$k=$kv[0];$v=$kv[1];if($l.PSObject.Properties[$k]){$l.$k=$v}else{$l|Add-Member -NotePropertyName $k -NotePropertyValue $v}};[System.IO.File]::WriteAllText($f,($cfg|ConvertTo-Json -Depth 12),(New-Object System.Text.UTF8Encoding($false)));Write-Host '[OK] launcher-config.json updated (series-s, 1280x720, cardBudget=4300MB, keptMipsMb=64MB, mipBias=0.0)'"

set "INI_PATH="
for /f "delims=" %%I in ('dir /b /s "%LAUNCH_WD%\data\settings.ini" 2^>nul') do set "INI_PATH=%%I"
if not defined INI_PATH if exist "%LAUNCH_WD%\data\7952987A\settings.ini" set "INI_PATH=%LAUNCH_WD%\data\7952987A\settings.ini"
if not defined INI_PATH (
    echo [ERROR] settings.ini not found under %LAUNCH_WD%\data\
    pause
    exit /b 1
)

set "PRESET_PATH=%TEMP%\vodka-gtx-preset.ini"
> "%PRESET_PATH%" (
    echo resolution = 1280x720
    echo scaling_mode = 1/2
    echo upscaler = fsr
    echo upscaler_mode = performance
    echo upscaler_sharpening = 0.5
    echo taa = 1
    echo vrs_enabled = off
    echo ray_reconstruction = off
    echo neural_rendering = off
    echo depth_of_field = off
    echo motion_blur = off
    echo heat_haze = off
    echo vignette = off
    echo aim_vignette = off
    echo dark_edges = off
    echo map_msaa = off
    echo texture_detail = 2 levels down
    echo texture_streaming_quality = low
    echo max_tex_upgrades_per_frame = 2
    echo decoration_resolution_shift = 3
    echo manual_mip_bias = 0
    echo tex_lod_scale_global = 0.25
    echo tex_lod_scale_mat_high = 0.0625
    echo tex_lod_scale_mat_med = 0.125
    echo tex_lod_scale_mat_low = 0.25
    echo tex_lod_scale_buildings = 0.25
    echo tex_lod_scale_objects = 0.25
    echo tex_lod_scale_hd = 0.25
    echo tex_lod_scale_orphan_hd = 0.25
    echo tex_lod_scale_lod = 0.5
    echo draw_scale = 25%%
    echo lod_scale = 0.25
    echo grass_lod = 0.25
    echo small_cull_threshold = 4
    echo traffic_density = 15%%
    echo crowd_density = 15%%
    echo vehicle_hd_count = 0
    echo vehicle_max_texture_quality = low
    echo ped_max_texture_quality = low
    echo ped_prop_max_texture_quality = low
    echo weapon_max_texture_quality = low
    echo damage_models_enabled = off
    echo directional_shadow_quality = low
    echo local_shadow_quality = low
    echo directional_screen_space_shadow_quality = 0
    echo world_height_shadow_quality = 0
    echo shadow_alpha_shadow_quality = low
    echo shadow_alpha_tinted_shadows = off
    echo shadow_grass_shadows = low
    echo shadow_long_shadows = off
    echo shadow_particle_shadows = off
    echo shadow_soft_shadows = low
    echo rt_directional_shadows = low
    echo rt_local_shadows = low
    echo rt_lod_light_shadows = off
    echo rt_dynamic_shadows = off
    echo bvh_quality = low
    echo global_illumination_quality = low
    echo lighting_quality = low
    echo reflection_quality = low
    echo mirror_quality = low
    echo ssro_sample_count = 1
    echo water_reflection_ssr = off
    echo water_reflection_res_x = 256
    echo water_reflection_res_y = 128
    echo volumetrics_quality = low
    echo volumetrics_lighting_quality = low
    echo volumetrics_raymarch_resolution_unclamped = off
    echo timecycle_quality = low
    echo lens_flares_screen_res_div_exponent = 4
    echo particle_quality = low
    echo decal_quality = low
    echo tessellation = low
    echo tree_quality = low
    echo tree_tessellation_enabled = off
    echo imposter_quality = low
    echo pom_quality = low
    echo alpha_transmission = low
    echo subsurface_scatter_quality = low
    echo deepsurface_quality = low
    echo fur_display_quality = low
    echo water_quality = low
    echo water_lighting_quality = low
    echo water_simulation_quality = low
    echo water_surface_wave_sim_quality = low
    echo water_tessellation_quality = low
)
powershell -NoProfile -Command "$f=$env:INI_PATH;$pr=$env:PRESET_PATH;if(-not (Test-Path -LiteralPath $f) -or -not (Test-Path -LiteralPath $pr)){exit 0};$bak=$f+'.bak';if(-not (Test-Path -LiteralPath $bak)){Copy-Item -LiteralPath $f -Destination $bak -Force};$m=@{};foreach($ln in (Get-Content -LiteralPath $pr -Encoding UTF8)){if($ln -match '^([a-zA-Z0-9_]+)\s*=\s*(.+)$'){$m[$matches[1]]=$matches[2].Trim()}};$lines=[System.Collections.Generic.List[string]]::new();foreach($ln in (Get-Content -LiteralPath $f -Encoding UTF8)){$lines.Add($ln)};$drop=@('hair_gpu_memory_budget','hair_simulation_quality','async_compute_enabled');$lines=[System.Collections.Generic.List[string]]($lines|Where-Object{if($_.Trim() -match '^([a-zA-Z0-9_]+)\s*='){$drop -notcontains $matches[1]}else{$true}});$seen=@{};for($i=0;$i -lt $lines.Count;$i++){$t=$lines[$i].Trim();if($t -match '^([a-zA-Z0-9_]+)\s*='){$k=$matches[1];if($m.ContainsKey($k)){$lines[$i]=$k+' = '+$m[$k];$seen[$k]=$true}}};foreach($k in $m.Keys){if(-not $seen.ContainsKey($k)){$lines.Add($k+' = '+$m[$k])}};[System.IO.File]::WriteAllText($f,($lines -join [Environment]::NewLine)+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)));Write-Host ('[OK] settings.ini updated ('+$m.Count+' keys, backup: settings.ini.bak)')"
if exist "%PRESET_PATH%" del /f /q "%PRESET_PATH%" >nul 2>&1
echo.
if exist "%LAUNCH_WD%\fsr\amd_fidelityfx_framegeneration_dx12.dll" (
    echo [OK] FSR 2x Frame Generation DLL found! Run toggle-frame-gen-2x.bat to turn 2x FG on/off.
) else (
    echo [INFO] FSR DLLs missing in fsr\ - scaling_mode=1/2 ^(640x360 -^> 1280x720^) is active.
    echo [INFO] Install FSR in Launcher -^> System -^> Get Runtimes to unlock FSR 3.1 + 2x FG.
)
echo [OK] Done! Backups saved as settings.ini.bak and launcher-config.json.bak.
pause
exit /b 0
