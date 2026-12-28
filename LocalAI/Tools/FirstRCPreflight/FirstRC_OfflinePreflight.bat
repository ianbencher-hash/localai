@echo off
setlocal
title LocalAI First-RC Read-Only Preflight

echo ============================================================
echo   LocalAI First-RC Read-Only Inventory / Offline Preflight
echo ============================================================
echo.
echo This tool reads only its explicit allowlist of LocalAI files
echo and selected Windows metadata. It does not start any runtime.
echo.

set "SCRIPT=%~dp0FirstRC_OfflinePreflight.ps1"
set "MANIFEST=%~dp0FirstRC_OfflineArtifactManifest.json"

if not exist "%SCRIPT%" (
    echo ERROR: Preflight script not found:
    echo %SCRIPT%
    set "EXITCODE=3"
    goto :finish
)
if not exist "%MANIFEST%" (
    echo ERROR: Offline artifact manifest not found:
    echo %MANIFEST%
    set "EXITCODE=3"
    goto :finish
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -ManifestPath "%MANIFEST%"
set "EXITCODE=%ERRORLEVEL%"

:finish
echo.
if "%EXITCODE%"=="0" (
    echo Inventory completed. Overall first-RC readiness remains UNVERIFIED
    echo until the separate host, no-bypass, runtime and semantic gates pass.
) else if "%EXITCODE%"=="1" (
    echo Inventory completed: required artifacts are missing. See the report.
) else if "%EXITCODE%"=="2" (
    echo Inventory completed: a required identity or configuration mismatch
    echo was detected. Stop and preserve the report for review.
) else (
    echo Preflight did not complete successfully. See the error above.
)
echo.
echo Exit code: %EXITCODE%
echo Report folder: %LOCALAPPDATA%\LocalAI\FirstRC-Preflight-Reports
echo.
pause
exit /b %EXITCODE%
