@echo off
setlocal
pushd "%~dp0"
echo LocalAI Standalone Model Benchmark Workbench hotfix v0.16.1
echo.
echo Running preflight-only validation. No workspace files will be changed during this pass.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_StandaloneBenchmarkWorkbench_Hotfix_v0.16.1.ps1" -PreflightOnly
if errorlevel 1 goto failed
echo.
echo Preflight passed. The installer will repeat all checks before installation.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_StandaloneBenchmarkWorkbench_Hotfix_v0.16.1.ps1"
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
