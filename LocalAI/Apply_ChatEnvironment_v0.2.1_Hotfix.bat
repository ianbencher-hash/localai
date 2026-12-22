@echo off
setlocal
set "HOTFIX_SCRIPT=%~dp0Apply_ChatEnvironment_v0.2.1_Hotfix.ps1"
if not exist "%HOTFIX_SCRIPT%" (
  echo Hotfix script not found: %HOTFIX_SCRIPT%
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%HOTFIX_SCRIPT%"
set "EXITCODE=%ERRORLEVEL%"
echo.
if not "%EXITCODE%"=="0" (
  echo Hotfix failed with exit code %EXITCODE%.
) else (
  echo Hotfix completed.
)
pause
endlocal & exit /b %EXITCODE%
