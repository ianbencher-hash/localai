@echo off
setlocal
cd /d "%~dp0"
echo LocalAI v0.15.5 - Benchmark Review Packet and Reliability Repair
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_BenchmarkReviewPacket_v0.15.5.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Review the message above.
  pause
  exit /b 1
)
echo.
echo Update completed. Restart LocalAI before running diagnostics.
pause
exit /b 0
