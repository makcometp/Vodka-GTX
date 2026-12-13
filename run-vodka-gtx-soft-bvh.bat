@echo off
setlocal
rem EXPERIMENTAL ONLY: software BVH traversal via XboxBvhBuilder.dll.
rem WARNING: Known to cause GPU TDR hang (0x887A0006) / 0xC0000005 on GTX 1660 SUPER.
rem Use run-vodka-gtx.bat instead for stable gameplay.
set LARP_RT=soft-bvh
if "%~1"=="" (
  if exist "%~dp0vodka-launcher.exe" (
    start "" "%~dp0vodka-launcher.exe"
    exit /b 0
  )
)
"%~dp0vodka.exe" %*
endlocal
