@echo off
setlocal
set "ROOT=%~dp0"
echo LocalAI Standalone Benchmark Workbench v0.16.4 - post-run idle phases
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%Apply_LocalAI_StandaloneBenchmarkWorkbench_Hotfix_v0.16.4.ps1"
if errorlevel 1 (
  echo.
  echo Installer failed. Review the PowerShell error above. No automatic retry will be attempted.
  pause
  exit /b 1
)
echo.
echo Installer finished.
pause
endlocal
