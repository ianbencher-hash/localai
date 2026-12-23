@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_GenerationPipeline_v0.3.0.ps1"
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" (
  echo Update failed. Read the message above and do not delete the backup folder.
) else (
  echo Update completed. Start LocalAI with Start_LocalAI.bat.
)
echo.
pause
exit /b %RC%
