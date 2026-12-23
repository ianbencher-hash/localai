@echo off
setlocal
cd /d "%~dp0"
echo LocalAI Standalone Benchmark Workbench v0.16.3 - batch queue builder
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_StandaloneBenchmarkWorkbench_Hotfix_v0.16.3.ps1" -PreflightOnly
if errorlevel 1 (
  echo.
  echo Preflight failed. No workspace files were changed by this pass.
  pause
  exit /b 1
)
echo.
echo Preflight passed. Starting installer, which repeats preflight before changes.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_StandaloneBenchmarkWorkbench_Hotfix_v0.16.3.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed or was rolled back. Review the PowerShell error above.
  pause
  exit /b 1
)
echo.
echo Installation completed.
pause
