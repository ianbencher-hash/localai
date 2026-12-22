@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_KestrelNemotronFailureClassifier_v0.15.4.ps1"
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" echo Installation failed. Review the error above.
if "%RC%"=="0" echo LocalAI v0.15.4 installed successfully.
pause
exit /b %RC%
