@echo off
setlocal
set "WORKSPACE=C:\LocalAI"
set "SCRIPT=%WORKSPACE%\Tools\Qwen35RuntimeKit\Build_RustingStrataExperimental.ps1"
if not exist "%WORKSPACE%\Config\Launcher.json" (
  echo LocalAI workspace was not found at "%WORKSPACE%".
  pause
  exit /b 2
)
if not exist "%SCRIPT%" (
  echo Experimental RustingStrata build script is missing: "%SCRIPT%"
  pause
  exit /b 2
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -WorkspaceRoot "%WORKSPACE%"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo Experimental RustingStrata build failed with exit code %RC%.
)
pause
exit /b %RC%
