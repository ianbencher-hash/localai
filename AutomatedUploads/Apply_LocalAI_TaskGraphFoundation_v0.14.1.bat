@echo off
setlocal
cd /d "%~dp0"
echo Installing LocalAI Pipeline Diagnostics and Prompt Obligation Contract v0.14.1...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_TaskGraphFoundation_v0.14.1.ps1"
if errorlevel 1 (
  echo Installation failed. Review the error above.
  pause
  exit /b 1
)
pause
