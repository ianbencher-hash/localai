@echo off
setlocal
set "UPDATE_SCRIPT=%~dp0Apply_ChatEnvironment_Update.ps1"
if not exist "%UPDATE_SCRIPT%" (
  echo Update script not found: %UPDATE_SCRIPT%
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%UPDATE_SCRIPT%"
set "EXITCODE=%ERRORLEVEL%"
echo.
if not "%EXITCODE%"=="0" (
  echo Update failed with exit code %EXITCODE%.
) else (
  echo Update completed.
)
pause
endlocal & exit /b %EXITCODE%
