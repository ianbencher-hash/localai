@echo off
setlocal EnableExtensions DisableDelayedExpansion
title LocalAI Nightly Batch Sampler Repair Installer v0.8
color 0B
rem Keep this BAT beside Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.4.ps1.
rem Parenthesis-free flow supports spaces and parentheses in extraction paths.
set "WORKSPACE=C:\LocalAI"
set "REPAIR=%~dp0Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.4.ps1"
set "POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not defined TEMP set "TEMP=%SystemRoot%\Temp"
if not exist "%TEMP%\\." set "TEMP=%SystemRoot%\Temp"
set "RUN_ID=%RANDOM%_%RANDOM%"
set "LOG=%TEMP%\LocalAI_SamplerRepair_Installer_v0.8_%RUN_ID%.log"
set "CHILDLOG=%TEMP%\LocalAI_SamplerRepair_Installer_v0.8_%RUN_ID%_preflight.txt"
> "%LOG%" echo LOCALAI_NIGHTLY_BATCH_SAMPLER_REPAIR_INSTALLER_V0.8
if not exist "%LOG%" goto LOG_CREATE_FAILED
>> "%LOG%" echo Started: %DATE% %TIME%
>> "%LOG%" echo BAT=%~f0
>> "%LOG%" echo REPAIR=%REPAIR%
>> "%LOG%" echo WORKSPACE=%WORKSPACE%
>> "%LOG%" echo POWERSHELL=%POWERSHELL%
if not exist "%WORKSPACE%\\." goto WORKSPACE_MISSING
if not exist "%REPAIR%" goto REPAIR_MISSING
if not exist "%POWERSHELL%" goto POWERSHELL_MISSING
:MENU
cls
echo ============================================================
echo   LocalAI Nightly Batch Sampler Repair Installer v0.8
echo ============================================================
echo Workspace: %WORKSPACE%
echo.
echo 1. Read-only preflight
echo 2. Apply repair with backups, regression test and rollback
echo Q. Quit
echo.
echo Option 2 reruns preflight and requires typing APPLY.
echo No queue is built and no model or benchmark is run.
choice /C 12Q /N /M "Select 1, 2 or Q: "
if errorlevel 3 goto QUIT
if errorlevel 2 goto APPLY
if errorlevel 1 goto PREFLIGHT
goto MENU
:PREFLIGHT
>> "%LOG%" echo [%DATE% %TIME%] PREFLIGHT_START
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%REPAIR%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] PREFLIGHT_EXIT_CODE=%RESULT%
if not exist "%CHILDLOG%" goto CHILDLOG_MISSING
type "%CHILDLOG%"
type "%CHILDLOG%" >> "%LOG%"
if not "%RESULT%"=="0" goto PREFLIGHT_FAILED
echo READ-ONLY PREFLIGHT PASSED. No files changed.
>> "%LOG%" echo RESULT=READ_ONLY_PREFLIGHT_PASSED
goto RETURN_MENU
:PREFLIGHT_FAILED
echo PREFLIGHT FAILED. Installation is blocked.
>> "%LOG%" echo RESULT=READ_ONLY_PREFLIGHT_FAILED
goto RETURN_MENU
:APPLY
echo.
echo The engine rechecks all exact source baselines and creates verified backups.
echo It requires the exact word APPLY before writing.
echo It verifies installed candidate hashes and runs the regression test.
echo Failure triggers restoration from verified backups.
echo No queue or inference operation is performed.
>> "%LOG%" echo [%DATE% %TIME%] APPLY_START
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%REPAIR%" -WorkspaceRoot "%WORKSPACE%"
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] APPLY_EXIT_CODE=%RESULT%
if "%RESULT%"=="0" echo SAMPLER REPAIR AND REGRESSION TEST PASSED.
if not "%RESULT%"=="0" echo APPLY FAILED. Read visible output for rollback status.
echo Installer log: %LOG%
pause
endlocal & exit /b %RESULT%
:RETURN_MENU
echo.
echo Installer log: %LOG%
pause
goto MENU
:CHILDLOG_MISSING
set "RESULT=1"
echo ERROR: No preflight child output file.
>> "%LOG%" echo ERROR=PREFLIGHT_CHILDLOG_MISSING
goto RETURN_MENU
:WORKSPACE_MISSING
set "RESULT=1"
echo ERROR: Workspace missing: %WORKSPACE%
goto FATAL
:REPAIR_MISSING
set "RESULT=1"
echo ERROR: Repair PS1 missing: %REPAIR%
goto FATAL
:POWERSHELL_MISSING
set "RESULT=1"
echo ERROR: Windows PowerShell missing: %POWERSHELL%
goto FATAL
:LOG_CREATE_FAILED
set "RESULT=1"
echo ERROR: Cannot create log under %TEMP%.
goto NO_LOG
:QUIT
set "RESULT=0"
echo No files were changed by quitting.
:FATAL
echo Installer log: %LOG%
pause
endlocal & exit /b %RESULT%
:NO_LOG
pause
endlocal & exit /b 1
