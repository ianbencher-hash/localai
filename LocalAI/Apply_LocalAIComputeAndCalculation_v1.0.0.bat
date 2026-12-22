@echo off
setlocal
cd /d "%~dp0"
title LocalAI Compute Policy and Calculation Verifier v1.0.0
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAIComputeAndCalculation_v1.0.0.ps1"
if errorlevel 1 (
  echo.
  echo Update failed. Read the message above.
  pause
  exit /b 1
)
echo.
pause
endlocal
