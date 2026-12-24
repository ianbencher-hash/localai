@echo off
setlocal
set "SCRIPT=%~dp0Install_Qwen35Inference_v0.2.0.ps1"
if not exist "%SCRIPT%" (
  echo Installer script is missing: "%SCRIPT%"
  pause
  exit /b 2
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -WorkspaceRoot "C:\LocalAI"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo Qwen module installation failed with exit code %RC%.
) else (
  echo.
  echo Qwen module installation completed.
)
pause
exit /b %RC%
