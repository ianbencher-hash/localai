@echo off
setlocal
set "ROOT=%~dp0"
echo LocalAI Integrated Execution Campaign v0.5
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%Install_LocalAI_ExecutionCampaign_v0.5.ps1"
if errorlevel 1 (
  echo.
  echo Installation or regression checks failed. Review the error above.
  pause
  exit /b 1
)
echo.
echo Installation and regression checks completed.
echo Restart Start_LocalAI.bat, then open Integrated Benchmark and Execution Campaign.
pause
endlocal
