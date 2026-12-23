@echo off
setlocal EnableExtensions DisableDelayedExpansion
title LocalAI Sampler Repair Preflight Probe v0.6
color 0B
rem Isolated read-only invocation of the BOM-safe repair engine.
rem Keep this BAT beside Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1.
set "WORKSPACE=C:\LocalAI"
set "REPAIR=%~dp0Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1"
set "POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not defined TEMP set "TEMP=%SystemRoot%\Temp"
if not exist "%TEMP%\." set "TEMP=%SystemRoot%\Temp"
set "RUN_ID=%RANDOM%_%RANDOM%"
set "LOG=%TEMP%\LocalAI_SamplerRepair_PreflightProbe_v0.6_%RUN_ID%.log"
set "CHILDLOG=%TEMP%\LocalAI_SamplerRepair_PreflightProbe_v0.6_%RUN_ID%_child.txt"
> "%LOG%" echo LOCALAI_SAMPLER_REPAIR_PREFLIGHT_PROBE_V0.5
if not exist "%LOG%" (
    echo ERROR: Could not create the diagnostic log under %TEMP%
    pause
    endlocal
    exit /b 1
)
>> "%LOG%" echo Started: %DATE% %TIME%
>> "%LOG%" echo BAT=%~f0
>> "%LOG%" echo REPAIR=%REPAIR%
>> "%LOG%" echo WORKSPACE=%WORKSPACE%
>> "%LOG%" echo POWERSHELL=%POWERSHELL%
>> "%LOG%" echo CHILDLOG=%CHILDLOG%
echo ============================================================
echo   LocalAI Sampler Repair Preflight Probe v0.6
echo ============================================================
echo.
echo This performs only the read-only -PreflightOnly check.
echo It checks candidate preparation and the UTF-8-with-BOM repair policy.
echo It does not install files, create backups, build a queue or run inference.
echo.
if not exist "%WORKSPACE%\." (
    echo ERROR: LocalAI workspace not found: %WORKSPACE%
    >> "%LOG%" echo PRECHECK_FAILED=WORKSPACE_MISSING
    goto PRECHECK_FAILED
)
if not exist "%REPAIR%" (
    echo ERROR: Companion repair script missing:
    echo %REPAIR%
    >> "%LOG%" echo PRECHECK_FAILED=REPAIR_SCRIPT_MISSING
    goto PRECHECK_FAILED
)
if not exist "%POWERSHELL%" (
    echo ERROR: Windows PowerShell 5.1 missing:
    echo %POWERSHELL%
    >> "%LOG%" echo PRECHECK_FAILED=POWERSHELL_MISSING
    goto PRECHECK_FAILED
)
>> "%LOG%" echo [%DATE% %TIME%] PRECHECKS_PASSED
echo Main log: %LOG%
echo Child log: %CHILDLOG%
echo.
echo Press a key to start the read-only preflight.
pause
>> "%LOG%" echo [%DATE% %TIME%] EXACT_REPAIR_PREFLIGHT_CALL_BEFORE
echo.
echo CHECKPOINT BEFORE: invoking the corrected repair engine.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%REPAIR%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] EXACT_REPAIR_PREFLIGHT_CALL_AFTER EXIT_CODE=%RESULT%
echo.
echo CHECKPOINT AFTER: PowerShell returned. Exit code: %RESULT%
if exist "%CHILDLOG%" (
    type "%CHILDLOG%"
    type "%CHILDLOG%" >> "%LOG%"
) else (
    echo ERROR: No child output file was created.
    >> "%LOG%" echo CHILD_OUTPUT_FILE_EXISTS=NO
)
if "%RESULT%"=="0" (
    >> "%LOG%" echo RESULT=READ_ONLY_PREFLIGHT_RETURNED_ZERO
    echo.
    echo READ-ONLY PREFLIGHT RETURNED EXIT CODE 0.
) else (
    >> "%LOG%" echo RESULT=READ_ONLY_PREFLIGHT_RETURNED_NONZERO
    echo.
    echo READ-ONLY PREFLIGHT RETURNED NON-ZERO.
)
goto FINISH
:PRECHECK_FAILED
set "RESULT=1"
:FINISH
echo.
echo Main log: %LOG%
echo Child log: %CHILDLOG%
echo The probe will now pause. Press a key only after reading this report.
pause
endlocal
exit /b 0
