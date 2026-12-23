@echo off
setlocal
set "SCRIPT=%~dp0Download_Qwen35_InferenceRuntimes.ps1"
if not exist "%SCRIPT%" (
  echo Runtime downloader script is missing: "%SCRIPT%"
  pause
  exit /b 2
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo Runtime download failed with exit code %RC%.
  pause
)
exit /b %RC%
