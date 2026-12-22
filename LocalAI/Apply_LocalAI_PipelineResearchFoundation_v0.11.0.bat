@echo off
setlocal
cd /d "%~dp0"
echo Installing LocalAI Pipeline Research Foundation v0.11.0...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_PipelineResearchFoundation_v0.11.0.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Read the error above.
  pause
  exit /b 1
)
echo.
echo Installation completed. Run Pipeline Runner option 10.
pause
endlocal
