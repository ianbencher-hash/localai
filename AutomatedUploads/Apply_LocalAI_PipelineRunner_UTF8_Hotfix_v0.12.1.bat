@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_PipelineRunner_UTF8_Hotfix_v0.12.1.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" echo Hotfix failed. Read the error above. No unverified replacement was made.
pause
exit /b %RC%
