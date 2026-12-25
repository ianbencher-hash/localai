@echo off
setlocal
title LocalAI Integrated Benchmark Campaigns
set "WORKSPACE=%~dp0"
set "SCRIPT=%WORKSPACE%Launcher\Modules\ExecutionCampaignCenter\run.ps1"
set "MODULE=%WORKSPACE%Launcher\Modules\ExecutionCampaignCenter"
if not exist "%SCRIPT%" (
    echo Integrated benchmark campaign module is missing.
    echo Expected: %SCRIPT%
    pause
    exit /b 2
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -WorkspaceRoot "%WORKSPACE%" -ModuleRoot "%MODULE%"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" echo Campaign menu exited with error code %RESULT%.
pause
exit /b %RESULT%
