@echo off
setlocal EnableExtensions DisableDelayedExpansion
title LocalAI Sampler Repair Preflight Probe v0.7
color 0B

rem Parenthesis-free CMD flow: safe for extraction paths containing parentheses.
rem Keep this BAT beside Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1.
set "WORKSPACE=C:\LocalAI"
set "REPAIR=%~dp0Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1"
set "POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not defined TEMP set "TEMP=%SystemRoot%\Temp"
if not exist "%TEMP%\." set "TEMP=%SystemRoot%\Temp"
set "RUN_ID=%RANDOM%_%RANDOM%"
set "LOG=%TEMP%\LocalAI_SamplerRepair_PreflightProbe_v0.7_%RUN_ID%.log"
set "CHILDLOG=%TEMP%\LocalAI_SamplerRepair_PreflightProbe_v0.7_%RUN_ID%_child.txt"

> "%LOG%" echo LOCALAI_SAMPLER_REPAIR_PREFLIGHT_PROBE_V0.7
if not exist "%LOG%" goto LOG_CREATE_FAILED
>> "%LOG%" echo Started: %DATE% %TIME%
>> "%LOG%" echo BAT=%~f0
>> "%LOG%" echo REPAIR=%REPAIR%
>> "%LOG%" echo WORKSPACE=%WORKSPACE%
>> "%LOG%" echo POWERSHELL=%POWERSHELL%
>> "%LOG%" echo CHILDLOG=%CHILDLOG%

echo ============================================================
echo   LocalAI Sampler Repair Preflight Probe v0.7
echo ============================================================
echo.
echo Read-only -PreflightOnly check. No installation, queue or inference.
echo This launcher supports spaces and parentheses in its folder path.
echo.

if not exist "%WORKSPACE%\." goto WORKSPACE_MISSING
if not exist "%REPAIR%" goto REPAIR_MISSING
if not exist "%POWERSHELL%" goto POWERSHELL_MISSING

>> "%LOG%" echo [%DATE% %TIME%] PRECHECKS_PASSED
echo Main log: %LOG%
echo Child log: %CHILDLOG%
echo.
echo Press a key to start the read-only preflight.
pause

>> "%LOG%" echo [%DATE% %TIME%] EXACT_REPAIR_PREFLIGHT_CALL_BEFORE
echo.
echo CHECKPOINT BEFORE: invoking the v0.17.3 repair engine.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%REPAIR%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] EXACT_REPAIR_PREFLIGHT_CALL_AFTER EXIT_CODE=%RESULT%
echo.
echo CHECKPOINT AFTER: PowerShell returned. Exit code: %RESULT%

if not exist "%CHILDLOG%" goto CHILDLOG_MISSING
type "%CHILDLOG%"
type "%CHILDLOG%" >> "%LOG%"
if not "%RESULT%"=="0" goto PREFLIGHT_NONZERO

>> "%LOG%" echo RESULT=READ_ONLY_PREFLIGHT_RETURNED_ZERO
echo.
echo READ-ONLY PREFLIGHT RETURNED EXIT CODE 0.
goto FINISH

:WORKSPACE_MISSING
set "RESULT=1"
echo ERROR: LocalAI workspace not found: %WORKSPACE%
>> "%LOG%" echo PRECHECK_FAILED=WORKSPACE_MISSING
goto FINISH

:REPAIR_MISSING
set "RESULT=1"
echo ERROR: Companion repair script missing:
echo %REPAIR%
>> "%LOG%" echo PRECHECK_FAILED=REPAIR_SCRIPT_MISSING
goto FINISH

:POWERSHELL_MISSING
set "RESULT=1"
echo ERROR: Windows PowerShell 5.1 executable missing:
echo %POWERSHELL%
>> "%LOG%" echo PRECHECK_FAILED=POWERSHELL_MISSING
goto FINISH

:CHILDLOG_MISSING
set "RESULT=1"
echo ERROR: PowerShell returned but no child output file exists.
>> "%LOG%" echo CHILD_OUTPUT_FILE_EXISTS=NO
goto FINISH

:PREFLIGHT_NONZERO
>> "%LOG%" echo RESULT=READ_ONLY_PREFLIGHT_RETURNED_NONZERO
echo.
echo READ-ONLY PREFLIGHT RETURNED NON-ZERO.
goto FINISH

:LOG_CREATE_FAILED
set "RESULT=1"
echo ERROR: Could not create the diagnostic log under %TEMP%.
goto EXIT_NO_LOG

:FINISH
echo.
echo Main log: %LOG%
echo Child log: %CHILDLOG%
echo The report is complete. The console will remain open at this pause.
pause
endlocal & exit /b %RESULT%

:EXIT_NO_LOG
pause
endlocal & exit /b 1
