@echo off
setlocal
cd /d "%~dp0"
echo LocalAI Task Scale / Sequential Drift Qualification v0.1.2
echo Extract the package contents directly into C:\LocalAI before running this file.
echo This package adds an offline, serial benchmark module and does not switch models.
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_TaskScaleDriftQualification_v0.1.2.ps1"
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" (echo Installation failed with exit code %RC%.) else (echo Installation completed.)
pause
exit /b %RC%
