@echo off
setlocal
cd /d "%~dp0"
echo LocalAI Kestrel Benchmark Council v0.10.2.3
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.4.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Review the error above.
  pause
  exit /b 1
)
echo.
echo Installation completed. Restart LocalAI and run Pipeline Runner option 10.
pause
