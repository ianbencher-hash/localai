@echo off
setlocal
cd /d "%~dp0"
echo LocalAI Kestrel Benchmark Council v0.10.2.2
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.2.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. No success is reported unless preflight and installation complete. Review the error above.
  pause
  exit /b 1
)
echo.
echo Installation completed. Restart LocalAI and run Pipeline Runner option 10.
pause
