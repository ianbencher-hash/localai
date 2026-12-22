@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_PipelineReliability_v0.10.0.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Review the error above and restore any required files from the timestamped backup if needed.
  pause
  exit /b 1
)
echo.
echo LocalAI Pipeline Reliability v0.10.0 installed.
pause
