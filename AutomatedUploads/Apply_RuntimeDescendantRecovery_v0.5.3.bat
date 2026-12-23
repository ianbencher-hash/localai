@echo off
setlocal
cd /d "%~dp0"
echo LocalAI Runtime Descendant-Recovery Hotfix v0.5.3
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_RuntimeDescendantRecovery_v0.5.3.ps1"
if errorlevel 1 (
  echo.
  echo Update failed. Review the message above.
  pause
  exit /b 1
)
echo.
pause
