@echo off
setlocal
pushd "%~dp0"
echo LocalAI Standalone Model Benchmark Workbench v0.16.0
 echo.
echo Running preflight-only validation. No workspace files will be changed during this pass.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_StandaloneBenchmarkWorkbench_v0.16.0.ps1" -PreflightOnly
if errorlevel 1 goto failed
echo.
echo Preflight passed. The installer will repeat validation before making changes.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_StandaloneBenchmarkWorkbench_v0.16.0.ps1"
if errorlevel 1 goto failed
echo.
echo Installation completed. Start LocalAI normally.
popd
pause
exit /b 0
:failed
echo.
echo Installation or preflight failed. No success is assumed; review the error above.
popd
pause
exit /b 1
