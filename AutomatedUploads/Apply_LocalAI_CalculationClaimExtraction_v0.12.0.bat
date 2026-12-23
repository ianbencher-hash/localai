@echo off
setlocal
cd /d "%~dp0"
echo LocalAI Calculation Claim Extraction and Gemma Kestrel v0.12.0
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_CalculationClaimExtraction_v0.12.0.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Read the message above.
  pause
  exit /b 1
)
echo.
echo Update completed. Restart LocalAI and run Pipeline Runner option 10.
pause
exit /b 0
