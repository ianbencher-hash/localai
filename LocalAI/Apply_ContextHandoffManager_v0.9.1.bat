@echo off
setlocal
echo LocalAI Context and Handoff Manager v0.9.1
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_ContextHandoffManager_v0.9.1.ps1"
if errorlevel 1 (
  echo.
  echo Update failed. Read the message above.
  pause
  exit /b 1
)
echo.
echo Update completed.
pause
