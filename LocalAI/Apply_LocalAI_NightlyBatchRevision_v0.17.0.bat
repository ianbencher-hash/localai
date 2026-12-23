@echo off
rem Keep the console open even if the launcher or a child command exits early.
if /i not "%~1"=="__LOCALAI_KEEP_OPEN" (
    "%ComSpec%" /d /k ""%~f0" __LOCALAI_KEEP_OPEN"
    exit /b
)
shift
setlocal
title LocalAI Nightly Batch Revision v0.17.0
color 0B

set "WORKSPACE=C:\LocalAI"
set "INSTALLER=%~dp0Apply_LocalAI_NightlyBatchRevision_v0.17.0.ps1"
set "TESTER=%WORKSPACE%\Tests\Benchmarks\Test-NightlyBatchRevision.ps1"

:MENU
cls
echo ============================================================
echo   LocalAI Nightly Batch Revision v0.17.0
echo ============================================================
echo.
echo   Workspace: %WORKSPACE%
echo   Package folder: %~dp0
echo.
echo   1. Check package and LocalAI workspace (read-only)
echo   2. Install revision (preflight, install, then regression test)
echo   3. Run regression test only
echo   4. Exit
echo.
set "CHOICE="
set /p "CHOICE=Select 1, 2, 3 or 4: "

if "%CHOICE%"=="1" goto PREFLIGHT
if "%CHOICE%"=="2" goto INSTALL
if "%CHOICE%"=="3" goto TEST
if "%CHOICE%"=="4" goto END
echo.
echo Invalid selection.
timeout /t 2 /nobreak >nul
goto MENU

:CHECK_COMMON
if not exist "%WORKSPACE%\" (
    echo.
    echo ERROR: LocalAI workspace was not found:
    echo %WORKSPACE%
    echo.
    echo This package expects LocalAI in C:\LocalAI.
    exit /b 1
)
if not exist "%INSTALLER%" (
    echo.
    echo ERROR: Installer script is missing:
    echo %INSTALLER%
    echo.
    echo Keep this BAT file beside the matching PS1 file.
    exit /b 1
)
where powershell.exe >nul 2>&1
if errorlevel 1 (
    echo.
    echo ERROR: Windows PowerShell (powershell.exe) was not found.
    exit /b 1
)
exit /b 0

:PREFLIGHT
call :CHECK_COMMON
if errorlevel 1 goto FAILED
echo.
echo Running read-only package and workspace checks...
echo No LocalAI files will be changed by this check.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%INSTALLER%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" goto FAILED
echo.
echo PREFLIGHT PASSED.
echo No LocalAI workspace files were changed.
echo.
pause
goto MENU

:INSTALL
call :CHECK_COMMON
if errorlevel 1 goto FAILED
echo.
echo STEP 1 OF 3: Running the read-only preflight...
echo Installation will not continue if preflight reports an error.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%INSTALLER%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" goto FAILED

echo.
echo STEP 2 OF 3: Starting the guarded installation.
echo Review the installer output. It will ask you to type APPLY.
echo Type APPLY only when the listed files and backup plan look correct.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%INSTALLER%" -WorkspaceRoot "%WORKSPACE%"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" goto FAILED

if not exist "%TESTER%" (
    echo.
    echo INSTALLATION REPORTED SUCCESS, BUT THE REGRESSION TEST FILE IS MISSING:
    echo %TESTER%
    echo.
    echo Do not start the nightly batch. Keep the installer backup.
    goto PAUSED
)

echo.
echo STEP 3 OF 3: Running the Windows PowerShell 5.1 regression test...
echo This test does not start model inference or modify the queue.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%TESTER%" -WorkspaceRoot "%WORKSPACE%"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" goto FAILED

echo.
echo INSTALLATION AND REGRESSION TEST COMPLETED SUCCESSFULLY.
echo The 80-job nightly queue has NOT been built or started.
echo The old queue has NOT been resumed or changed by this package.
echo The next step is to review the test output and then run the workbench preflight.
goto PAUSED

:TEST
if not exist "%TESTER%" (
    echo.
    echo The regression test was not found:
    echo %TESTER%
    echo.
    echo Install the revision first.
    goto PAUSED
)
where powershell.exe >nul 2>&1
if errorlevel 1 goto FAILED
echo.
echo Running the regression test only.
echo No model inference is started.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%TESTER%" -WorkspaceRoot "%WORKSPACE%"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" goto FAILED
echo.
echo REGRESSION TEST PASSED.
goto PAUSED

:FAILED
echo.
echo ============================================================
echo   OPERATION DID NOT COMPLETE SUCCESSFULLY
echo ============================================================
if not defined RESULT set "RESULT=1"
echo Exit code: %RESULT%
echo Read the error above. Do not start or resume the nightly batch.
echo Keep the complete console output for diagnosis.
echo.
:PAUSED
pause
goto MENU

:END
echo.
echo Exiting LocalAI revision installer.
endlocal
exit
