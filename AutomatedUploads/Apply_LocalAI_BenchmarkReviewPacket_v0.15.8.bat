@echo off
setlocal
cd /d "%~dp0"
echo LocalAI v0.15.8 - Benchmark Review Packet Reliability Repair
echo.
echo [1/2] Running installer preflight...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_BenchmarkReviewPacket_v0.15.8.ps1" -PreflightOnly
if errorlevel 1 goto :preflight_failed
echo.
echo [2/2] Preflight passed. Starting installation...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_BenchmarkReviewPacket_v0.15.8.ps1"
if errorlevel 1 goto :install_failed
echo.
echo Update completed. Restart LocalAI before running diagnostics.
pause
exit /b 0

:preflight_failed
echo.
echo Preflight failed. No workspace files were modified. Review the message above.
pause
exit /b 1

:install_failed
echo.
echo Installation failed. Review the message above and the verified rollback result.
pause
exit /b 1
