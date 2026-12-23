@echo off
setlocal
cd /d "%~dp0"
echo LocalAI DeepSeek Analysis Budget v0.9.2
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_DeepSeekAnalysisBudget_v0.9.2.ps1"
if errorlevel 1 (
  echo.
  echo Update failed. Read the message above.
) else (
  echo.
  echo Update completed.
)
pause
endlocal
