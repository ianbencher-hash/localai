@echo off
setlocal EnableExtensions DisableDelayedExpansion
title LocalAI Nightly Batch Revision v0.17.0
color 0B

rem User-facing entry point. Keep this BAT beside the matching self-contained PS1.
rem The original console is used directly; no extra shell window is launched.
set "WORKSPACE=C:\LocalAI"
set "INSTALLER=%~dp0Apply_LocalAI_NightlyBatchRevision_v0.17.0.ps1"
set "TESTER=%WORKSPACE%\Tests\Benchmarks\Test-NightlyBatchRevision.ps1"
set "POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not defined TEMP set "TEMP=%SystemRoot%\Temp"
set "LOG=%TEMP%\LocalAI_NightlyBatchRevision_v0.17.0_%RANDOM%_%RANDOM%.log"
> "%LOG%" echo LocalAI Nightly Batch Revision v0.17.0 launcher log
>> "%LOG%" echo Started: %DATE% %TIME%
>> "%LOG%" echo BAT: %~f0
>> "%LOG%" echo Workspace: %WORKSPACE%
>> "%LOG%" echo Installer: %INSTALLER%
>> "%LOG%" echo Regression test: %TESTER%
>> "%LOG%" echo PowerShell: %POWERSHELL%

:MENU
cls
set "RESULT="
echo ============================================================
echo   LocalAI Nightly Batch Revision v0.17.0
echo ============================================================
echo.
echo   Workspace: %WORKSPACE%
echo   Package folder: %~dp0
echo.
echo   1. Check package and LocalAI workspace (read-only)
echo   2. Install revision (preflight, guarded install, regression test)
echo   3. Run regression test only
echo   4. Exit
echo.
echo   Diagnostic log: %LOG%
echo.
>> "%LOG%" echo [%DATE% %TIME%] Menu displayed
choice /c 1234 /n /m "Select 1, 2, 3 or 4: "
set "MENU_CHOICE=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] Menu selection code: %MENU_CHOICE%
if "%MENU_CHOICE%"=="1" goto PREFLIGHT
if "%MENU_CHOICE%"=="2" goto INSTALL
if "%MENU_CHOICE%"=="3" goto TEST
if "%MENU_CHOICE%"=="4" goto END
>> "%LOG%" echo [%DATE% %TIME%] Invalid menu selection or cancelled choice.
goto MENU

:CHECK_COMMON
if not exist "%WORKSPACE%\NUL" (
    echo.
    echo ERROR: LocalAI workspace was not found: %WORKSPACE%
    echo This package expects LocalAI in C:\LocalAI.
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] ERROR: Workspace missing.
    exit /b 1
)
if not exist "%INSTALLER%" (
    echo.
    echo ERROR: Installer script is missing:
    echo %INSTALLER%
    echo Keep this BAT file beside the matching PS1 file.
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] ERROR: Companion installer missing.
    exit /b 1
)
if not exist "%POWERSHELL%" (
    echo.
    echo ERROR: Windows PowerShell 5.1 was not found:
    echo %POWERSHELL%
    set "RESULT=9009"
    >> "%LOG%" echo [%DATE% %TIME%] ERROR: Windows PowerShell executable missing.
    exit /b 1
)
exit /b 0

:PREFLIGHT
call :CHECK_COMMON
if errorlevel 1 goto FAILED
echo.
echo Running read-only package and workspace checks...
echo No LocalAI workspace files will be changed by this check.
echo The PowerShell report will appear after the check finishes.
echo.
set "CHILDLOG=%TEMP%\LocalAI_NightlyBatchRevision_v0.17.0_preflight_%RANDOM%_%RANDOM%.txt"
>> "%LOG%" echo [%DATE% %TIME%] Starting read-only preflight.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%INSTALLER%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] Read-only preflight exit code: %RESULT%
echo.
if exist "%CHILDLOG%" (
    type "%CHILDLOG%"
    type "%CHILDLOG%" >> "%LOG%"
) else (
    echo ERROR: No child-process output file was created.
    >> "%LOG%" echo ERROR: No child-process output file was created.
)
if not "%RESULT%"=="0" goto FAILED
echo.
echo PREFLIGHT PASSED.
echo No LocalAI workspace files were changed.
>> "%LOG%" echo [%DATE% %TIME%] PREFLIGHT PASSED.
goto PAUSE_RETURN

:INSTALL
call :CHECK_COMMON
if errorlevel 1 goto FAILED
echo.
echo STEP 1 OF 3: Running the read-only preflight...
echo Installation cannot continue if preflight reports an error.
echo.
set "CHILDLOG=%TEMP%\LocalAI_NightlyBatchRevision_v0.17.0_preflight_%RANDOM%_%RANDOM%.txt"
>> "%LOG%" echo [%DATE% %TIME%] INSTALL: Starting mandatory read-only preflight.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%INSTALLER%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] INSTALL: Preflight exit code: %RESULT%
echo.
if exist "%CHILDLOG%" (
    type "%CHILDLOG%"
    type "%CHILDLOG%" >> "%LOG%"
) else (
    echo ERROR: No preflight output file was created.
    >> "%LOG%" echo ERROR: No preflight output file was created.
)
if not "%RESULT%"=="0" goto FAILED

echo.
echo STEP 2 OF 3: Starting the guarded installation.
echo Review the installer output. It will ask you to type APPLY.
echo Type APPLY only when the listed files and backup plan look correct.
echo.
>> "%LOG%" echo [%DATE% %TIME%] INSTALL: Starting interactive guarded installer.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%INSTALLER%" -WorkspaceRoot "%WORKSPACE%"
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] INSTALL: Installer exit code: %RESULT%
if not "%RESULT%"=="0" goto FAILED

if not exist "%TESTER%" (
    echo.
    echo ERROR: Installation returned success, but the regression test file is missing:
    echo %TESTER%
    echo Do not start the nightly batch. Preserve the installer backup.
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] ERROR: Regression test file missing after installation.
    goto FAILED
)
echo.
echo STEP 3 OF 3: Running the Windows PowerShell 5.1 regression test...
echo This test does not start model inference or modify the queue.
echo The report will appear after the test finishes.
echo.
set "CHILDLOG=%TEMP%\LocalAI_NightlyBatchRevision_v0.17.0_regression_%RANDOM%_%RANDOM%.txt"
>> "%LOG%" echo [%DATE% %TIME%] INSTALL: Starting regression test.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%TESTER%" -WorkspaceRoot "%WORKSPACE%" > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] INSTALL: Regression test exit code: %RESULT%
echo.
if exist "%CHILDLOG%" (
    type "%CHILDLOG%"
    type "%CHILDLOG%" >> "%LOG%"
) else (
    echo ERROR: No regression-test output file was created.
    >> "%LOG%" echo ERROR: No regression-test output file was created.
)
if not "%RESULT%"=="0" goto FAILED
echo.
echo INSTALLATION AND REGRESSION TEST COMPLETED SUCCESSFULLY.
echo The 80-job nightly queue has NOT been built or started.
echo The original 100-job queue has NOT been resumed or changed by this package.
echo Review the output before proceeding to queue construction and dynamic preflight.
>> "%LOG%" echo [%DATE% %TIME%] INSTALL AND REGRESSION TEST PASSED.
goto PAUSE_RETURN

:TEST
if not exist "%WORKSPACE%\NUL" (
    echo.
    echo ERROR: LocalAI workspace was not found: %WORKSPACE%
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] TEST: Workspace missing.
    goto FAILED
)
if not exist "%TESTER%" (
    echo.
    echo ERROR: Regression test was not found:
    echo %TESTER%
    echo Install the revision first.
    set "RESULT=2"
    >> "%LOG%" echo [%DATE% %TIME%] TEST: Regression test file missing.
    goto FAILED
)
if not exist "%POWERSHELL%" (
    echo.
    echo ERROR: Windows PowerShell 5.1 was not found: %POWERSHELL%
    set "RESULT=9009"
    >> "%LOG%" echo [%DATE% %TIME%] TEST: Windows PowerShell executable missing.
    goto FAILED
)
echo.
echo Running the regression test only.
echo No model inference is started.
echo The report will appear after the test finishes.
echo.
set "CHILDLOG=%TEMP%\LocalAI_NightlyBatchRevision_v0.17.0_regression_%RANDOM%_%RANDOM%.txt"
>> "%LOG%" echo [%DATE% %TIME%] TEST: Starting regression test.
"%POWERSHELL%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%TESTER%" -WorkspaceRoot "%WORKSPACE%" > "%CHILDLOG%" 2>&1
set "RESULT=%ERRORLEVEL%"
>> "%LOG%" echo [%DATE% %TIME%] TEST: Regression test exit code: %RESULT%
echo.
if exist "%CHILDLOG%" (
    type "%CHILDLOG%"
    type "%CHILDLOG%" >> "%LOG%"
) else (
    echo ERROR: No regression-test output file was created.
    >> "%LOG%" echo ERROR: No regression-test output file was created.
)
if not "%RESULT%"=="0" goto FAILED
echo.
echo REGRESSION TEST PASSED.
>> "%LOG%" echo [%DATE% %TIME%] TEST: Regression test passed.
goto PAUSE_RETURN

:FAILED
if not defined RESULT set "RESULT=1"
echo.
echo ============================================================
echo   OPERATION DID NOT COMPLETE SUCCESSFULLY
echo ============================================================
echo Exit code: %RESULT%
echo Read the error above. Do not start or resume the nightly batch.
echo Diagnostic log: %LOG%
echo.
>> "%LOG%" echo [%DATE% %TIME%] OPERATION FAILED. Exit code: %RESULT%
goto PAUSE_RETURN

:PAUSE_RETURN
echo.
echo Diagnostic log retained at:
echo %LOG%
echo.
pause
goto MENU

:END
>> "%LOG%" echo [%DATE% %TIME%] User selected Exit.
echo.
echo Exiting LocalAI revision installer.
echo Diagnostic log: %LOG%
endlocal
exit /b 0
