@echo off
setlocal
cd /d "%~dp0"
echo Applying LocalAI Runtime Manager v0.4.0...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_RuntimeManager_v0.4.0.ps1"
set "RESULT=%ERRORLEVEL%"
echo.
if not "%RESULT%"=="0" (
  echo Installation failed. Read the message above before retrying.
) else (
  echo Installation completed.
)
pause
exit /b %RESULT%
