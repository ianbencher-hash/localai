@echo off
setlocal
cd /d "%~dp0"
echo LocalAI DeepSeek Reasoning-Only Handoff v0.10.1.1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_DeepSeekReasoningHandoff_v0.10.1.1.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. No success is reported unless preflight and installation complete. Review the error above.
  pause
  exit /b 1
)
echo.
echo Installation completed. Restart LocalAI and run Pipeline Runner option 10.
pause
