@echo off
setlocal
cd /d "%~dp0"
echo ============================================================
echo       LocalAI Multi-Model Pipeline v0.5.0 installer
echo ============================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_MultiModelPipeline_v0.5.0.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Read the error above. Existing files were backed up before replacement.
  pause
  exit /b 1
)
echo.
echo Installation completed. Restart Start_LocalAI.bat.
pause
endlocal
