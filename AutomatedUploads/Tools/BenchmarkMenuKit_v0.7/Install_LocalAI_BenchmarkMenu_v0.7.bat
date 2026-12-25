@echo off
setlocal
title LocalAI Benchmark Menu v0.7 Installer
set "SCRIPT=%~dp0Install_LocalAI_BenchmarkMenu_v0.7.ps1"
if not exist "%SCRIPT%" (
    echo Installer script was not found:
    echo %SCRIPT%
    pause
    exit /b 2
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" (
    echo.
    echo INSTALLATION FAILED. Review the error above.
) else (
    echo.
    echo Installation and regression checks completed.
)
pause
exit /b %RESULT%
