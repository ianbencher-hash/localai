@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_ExternalPipelineCorrections_v0.8.1.ps1"
if errorlevel 1 (
  echo.
  echo Update failed. Read the message above.
) else (
  echo.
  echo Update completed. Restart Start_LocalAI.bat.
)
echo.
pause
