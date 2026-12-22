@echo off
setlocal
cd /d "%~dp0"
echo LocalAI External Pipeline Corrections v0.8.2
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_ExternalPipelineCorrections_v0.8.2.ps1"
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
