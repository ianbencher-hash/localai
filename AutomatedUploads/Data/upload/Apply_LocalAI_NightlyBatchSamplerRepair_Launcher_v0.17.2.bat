@echo off
setlocal EnableExtensions DisableDelayedExpansion
title LocalAI Nightly Batch Sampler Repair Launcher v0.17.2
color 0B

rem Launcher reissue v0.17.2. Repair engine remains the unchanged v0.17.1 PS1.
rem Keep this BAT in the same folder as Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.ps1.
rem PowerShell is called directly and synchronously in this console. No secondary shell is used.
set "WORKSPACE=C:\LocalAI"
set "REPAIR=%~dp0Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.ps1"
set "TESTER=%WORKSPACE%\Tests\Benchmarks\Test-NightlyBatchRevision.ps1"
set "POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not defined TEMP set "TEMP=%SystemRoot%\Temp"
if not exist "%TEMP%\." set "TEMP=%SystemRoot%\Temp"
set "RUN_ID=%RANDOM%_%RANDOM%"
set "LOG=%TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.2_%RUN_ID%.log"
> "%LOG%" echo LocalAI Nightly Batch Sampler Repair launcher reissue v0.17.2
if not exist "%LOG%" (
    echo ERROR: Could not create the diagnostic log under:
    echo %TEMP%
    echo Check that the temporary folder is writable.
    pause
    endlocal
    exit /b 1
)
>> "%LOG%" echo Started: %DATE% %TIME%
>> "%LOG%" echo BAT: %~f0
>> "%LOG%" echo Workspace: %WORKSPACE%
>> "%LOG%" echo Repair engine: %REPAIR%
>> "%LOG%" echo Regression test: %TESTER%
>> "%LOG%" echo PowerShell: %POWERSHELL%
>> "%LOG%" echo Run ID: %RUN_ID%
>> "%LOG%" echo Invocation mode: direct synchronous Windows PowerShell 5.1 call in the current console

:MENU
set "RESULT="
set "MENU_CHOICE="
set "CHILDLOG="
cls
echo ============================================================
echo   LocalAI Nightly Batch Sampler Repair Launcher v0.17.2
echo ============================================================
echo.
echo   Workspace: %WORKSPACE%
echo   Package folder: %~dp0
echo   Repair engine: v0.17.1 (unchanged)
echo.
echo   1. Read-only preflight
echo   2. Apply repair (verified backup and regression test)
echo   3. Run regression test only
echo   4. Exit
echo.
echo   Diagnostic log: %LOG%
echo.
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT MENU: menu displayed; RESULT and CHILDLOG reset.
choice /c 1234 /n /m "Select 1, 2, 3 or 4: "
set "MENU_CHOICE=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT MENU RETURN: choice exit code %MENU_CHOICE%.
if "%MENU_CHOICE%"=="1" goto PREFLIGHT
if "%MENU_CHOICE%"=="2" goto INSTALL
if "%MENU_CHOICE%"=="3" goto TEST
if "%MENU_CHOICE%"=="4" goto END
>> "%LOG%" echo [%DATE% %TIME%] Invalid or cancelled menu choice.
echo.
echo Invalid menu selection. Returning to the menu.
pause
goto MENU

:CHECK_COMMON
if not exist "%WORKSPACE%\." (
    echo.
    echo ERROR: LocalAI workspace was not found: %WORKSPACE%
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] ERROR CHECK_COMMON: workspace missing.
    exit /b 1
)
if not exist "%REPAIR%" (
    echo.
    echo ERROR: Companion repair script is missing:
    echo %REPAIR%
    echo Keep the BAT and PS1 together in the same folder.
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] ERROR CHECK_COMMON: repair engine missing.
    exit /b 1
)
if not exist "%POWERSHELL%" (
    echo.
    echo ERROR: Windows PowerShell 5.1 was not found:
    echo %POWERSHELL%
    set "RESULT=9009"
    >> "%LOG%" echo [%DATE% %TIME%] ERROR CHECK_COMMON: PowerShell executable missing.
    exit /b 1
)
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT COMMON: workspace, repair engine and PowerShell paths exist.
exit /b 0

:PREFLIGHT
set "RESULT="
set "CHILDLOG="
call :CHECK_COMMON
if errorlevel 1 goto FAILED
echo.
echo READ-ONLY PREFLIGHT
echo No LocalAI workspace files will be changed by this option.
echo The PowerShell output will be displayed after the check returns.
echo.
set "CHILDLOG=%TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.2_preflight_%RUN_ID%.txt"
echo Child output log: %CHILDLOG%
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT PREFLIGHT 1: option 1 selected; read-only mode confirmed.
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT PREFLIGHT 2: about to invoke "%POWERSHELL%" directly in this console.
echo CHECKPOINT 1: BAT reached the preflight launch point.
echo CHECKPOINT 2: Calling Windows PowerShell 5.1 in this same console. Do not close this window.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%REPAIR%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT PREFLIGHT 3: PowerShell returned control to BAT; exit code %RESULT%.
echo.
echo CHECKPOINT 3: The BAT regained control. PowerShell exit code: %RESULT%
if exist "%CHILDLOG%" (
    type "%CHILDLOG%"
    type "%CHILDLOG%" >> "%LOG%"
) else (
    echo ERROR: No PowerShell child-output file exists.
    >> "%LOG%" echo ERROR: No PowerShell child-output file exists after return.
)
if not "%RESULT%"=="0" goto FAILED
echo.
echo PREFLIGHT PASSED. No LocalAI workspace files were changed.
>> "%LOG%" echo [%DATE% %TIME%] PREFLIGHT PASSED.
goto PAUSE_RETURN

:INSTALL
set "RESULT="
set "CHILDLOG="
call :CHECK_COMMON
if errorlevel 1 goto FAILED
echo.
echo GUARDED REPAIR
echo The repair engine performs its own source and plan checks before requesting approval.
echo It creates and verifies backups before replacing files, then runs the regression test.
echo It does NOT build or run the 80-job queue.
echo.
echo Review the PowerShell report. Type APPLY only if its proposed changes are correct.
echo.
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT REPAIR 1: option 2 selected; guarded repair is about to be invoked.
echo CHECKPOINT 1: BAT reached the guarded-repair launch point.
echo CHECKPOINT 2: Calling Windows PowerShell 5.1 in this same console.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%REPAIR%" -WorkspaceRoot "%WORKSPACE%"
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT REPAIR 3: PowerShell returned control to BAT; exit code %RESULT%.
echo.
echo CHECKPOINT 3: The BAT regained control. PowerShell exit code: %RESULT%
if not "%RESULT%"=="0" goto FAILED
echo.
echo REPAIR ENGINE RETURNED WITH EXIT CODE 0.
echo Read the PowerShell report above to distinguish an applied repair from cancellation.
echo The nightly queue has NOT been built or started.
>> "%LOG%" echo [%DATE% %TIME%] REPAIR ENGINE RETURNED EXIT CODE 0; inspect PowerShell report for final disposition.
goto PAUSE_RETURN

:TEST
set "RESULT="
set "CHILDLOG="
if not exist "%WORKSPACE%\." (
    echo.
    echo ERROR: LocalAI workspace was not found: %WORKSPACE%
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] TEST: workspace missing.
    goto FAILED
)
if not exist "%TESTER%" (
    echo.
    echo ERROR: Regression test was not found:
    echo %TESTER%
    echo Install the repair first, or verify the test path.
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] TEST: regression test missing.
    goto FAILED
)
if not exist "%POWERSHELL%" (
    echo.
    echo ERROR: Windows PowerShell 5.1 was not found:
    echo %POWERSHELL%
    set "RESULT=9009"
    >> "%LOG%" echo [%DATE% %TIME%] TEST: PowerShell executable missing.
    goto FAILED
)
echo.
echo Running the current Windows PowerShell 5.1 regression test only.
echo No model inference is started and no queue is built.
echo.
set "CHILDLOG=%TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.2_regression_%RUN_ID%.txt"
echo Regression output log: %CHILDLOG%
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT TEST 1: option 3 selected; regression file exists.
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT TEST 2: about to invoke PowerShell directly in this console.
echo CHECKPOINT 1: BAT reached the regression-test launch point.
echo CHECKPOINT 2: Calling Windows PowerShell 5.1 in this same console.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%TESTER%" -WorkspaceRoot "%WORKSPACE%" > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] CHECKPOINT TEST 3: PowerShell returned control to BAT; exit code %RESULT%.
echo.
echo CHECKPOINT 3: The BAT regained control. PowerShell exit code: %RESULT%
if exist "%CHILDLOG%" (
    type "%CHILDLOG%"
    type "%CHILDLOG%" >> "%LOG%"
) else (
    echo ERROR: No regression child-output file exists.
    >> "%LOG%" echo ERROR: No regression child-output file exists after return.
)
if not "%RESULT%"=="0" goto FAILED
echo.
echo REGRESSION TEST PASSED.
>> "%LOG%" echo [%DATE% %TIME%] REGRESSION TEST PASSED.
goto PAUSE_RETURN

:FAILED
if not defined RESULT set "RESULT=1"
echo.
echo ============================================================
echo   OPERATION DID NOT COMPLETE SUCCESSFULLY
echo ============================================================
echo Exit code: %RESULT%
echo Read the error above. Do not build or run the nightly queue.
echo Diagnostic log: %LOG%
>> "%LOG%" echo [%DATE% %TIME%] OPERATION FAILED. Exit code: %RESULT%.
goto PAUSE_RETURN

:PAUSE_RETURN
echo.
echo Diagnostic log retained at:
echo %LOG%
echo.
echo The window will remain here until a key is pressed.
pause
goto MENU

:END
>> "%LOG%" echo [%DATE% %TIME%] User selected Exit.
echo.
echo Exiting LocalAI sampler-repair launcher.
echo Diagnostic log: %LOG%
endlocal
exit /b 0
