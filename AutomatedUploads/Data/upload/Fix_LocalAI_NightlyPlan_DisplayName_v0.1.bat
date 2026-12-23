@echo off
setlocal EnableExtensions DisableDelayedExpansion
title LocalAI Nightly Plan DisplayName Hotfix v0.1
color 0B
set "WORKSPACE=C:\LocalAI"
set "SCRIPT=%~dp0Fix_LocalAI_NightlyPlan_DisplayName_v0.1.ps1"
set "POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%WORKSPACE%\\." goto WORKSPACE_MISSING
if not exist "%SCRIPT%" goto SCRIPT_MISSING
if not exist "%POWERSHELL%" goto POWERSHELL_MISSING
echo ============================================================
echo   LocalAI Nightly Plan DisplayName Hotfix v0.1
echo ============================================================
echo.
echo Adds the missing nightly plan display metadata and regression check.
echo Backs up and verifies both files before replacement.
echo Does not touch the active queue or model/runtime files.
echo.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -WorkspaceRoot "%WORKSPACE%"
set "RESULT=%ERRORLEVEL%"
echo.
echo Hotfix exit code: %RESULT%
pause
endlocal & exit /b %RESULT%
:WORKSPACE_MISSING
echo ERROR: LocalAI workspace not found: %WORKSPACE%
pause
endlocal & exit /b 1
:SCRIPT_MISSING
echo ERROR: Companion PowerShell script missing: %SCRIPT%
pause
endlocal & exit /b 1
:POWERSHELL_MISSING
echo ERROR: Windows PowerShell 5.1 executable missing: %POWERSHELL%
pause
endlocal & exit /b 1
