@echo off
setlocal
cd /d "%~dp0"
echo ============================================================
echo       LocalAI External Task Pipelines v0.8.0 installer
echo ============================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_ExternalPipelines_v0.8.0.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Read the error above. Existing files were backed up before replacement where possible.
  pause
  exit /b 1
)
echo.
echo Installation completed. Restart Start_LocalAI.bat.
pause
endlocal
