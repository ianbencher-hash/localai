@echo off
setlocal
cd /d "%~dp0"
echo LocalAI Context and Handoff Manager v0.9.0
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_ContextHandoffManager_v0.9.0.ps1"
if errorlevel 1 (
  echo.
  echo Update failed. Read the message above.
) else (
  echo.
  echo Update completed successfully.
)
echo.
pause
endlocal
