@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_TaskGraphFoundation_v0.14.0.ps1" %*
if errorlevel 1 (
  echo.
  echo Installation failed. Review the PowerShell error above.
  pause
  exit /b 1
)
echo.
echo Installation completed.
pause
exit /b 0
