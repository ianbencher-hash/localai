@echo off
setlocal
cd /d "%~dp0"
echo LocalAI DeepSeek Reasoning-Only Handoff v0.10.1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_DeepSeekReasoningHandoff_v0.10.1.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Read the error above. Existing files should remain backed up if copying had begun.
  pause
  exit /b 1
)
echo.
echo Installation completed. Restart LocalAI and run Pipeline Runner option 10.
pause
