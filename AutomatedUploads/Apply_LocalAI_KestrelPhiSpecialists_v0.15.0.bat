@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_KestrelPhiSpecialists_v0.15.0.ps1"
if errorlevel 1 (
  echo Installation failed. Review the error above.
  pause
  exit /b 1
)
echo LocalAI v0.15.0 installed.
pause
