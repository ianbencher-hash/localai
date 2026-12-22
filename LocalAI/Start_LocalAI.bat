@echo off
setlocal
rem Do not pass %~dp0 as a quoted PowerShell argument: it ends in a backslash,
rem which can interfere with Windows command-line quote parsing.
set "LAUNCHER_SCRIPT=%~dp0Launcher\Core\Launcher.ps1"
if not exist "%LAUNCHER_SCRIPT%" (
  echo LocalAI launcher core was not found.
  echo Expected: %LAUNCHER_SCRIPT%
  echo Extract the complete package into C:\LocalAI.
  pause
  exit /b 2
)
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%LAUNCHER_SCRIPT%"
set "EXITCODE=%ERRORLEVEL%"
if not "%EXITCODE%"=="0" (
  echo.
  echo Launcher exited with code %EXITCODE%.
  pause
)
endlocal & exit /b %EXITCODE%
