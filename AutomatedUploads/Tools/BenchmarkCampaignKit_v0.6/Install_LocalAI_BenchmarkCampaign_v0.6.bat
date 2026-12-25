@echo off
setlocal
set "ROOT=%~dp0"
echo LocalAI Benchmark Campaign v0.6
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%Install_LocalAI_BenchmarkCampaign_v0.6.ps1"
if errorlevel 1 (
  echo.
  echo Installation or regression checks failed. Review the error above.
  pause
  exit /b 1
)
echo.
echo Update completed. Restart Start_LocalAI.bat before running benchmarks.
pause
endlocal
