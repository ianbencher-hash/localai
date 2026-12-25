@echo off
setlocal
title LocalAI Qwen3.6 Semantic Pilot
:MENU
cls
echo ============================================================
echo             QWEN3.6 SEMANTIC PILOT
echo ============================================================
echo Each runtime has an independent seven-request pilot.
echo The 48-generation matrix is not available from this menu.
echo.
echo 1. RustingStrata 1.8.8 (corrected 96-token smoke required first)
echo 2. RustingStrata 1.8.9 (technical smoke already recorded)
echo 0. Return
echo.
set /p "CHOICE=Select a runtime: "
if "%CHOICE%"=="1" goto R188
if "%CHOICE%"=="2" goto R189
if "%CHOICE%"=="0" exit /b 0
echo Invalid selection.
pause
goto MENU

:R188
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Qwen36SemanticCampaign.ps1" -WorkspaceRoot "%~dp0.." -RuntimeVersion "1.8.8"
set "RESULT=%ERRORLEVEL%"
goto DONE

:R189
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Qwen36SemanticCampaign.ps1" -WorkspaceRoot "%~dp0.." -RuntimeVersion "1.8.9"
set "RESULT=%ERRORLEVEL%"
goto DONE

:DONE
if not "%RESULT%"=="0" (
 echo.
 echo Qwen3.6 pilot stopped with exit code %RESULT%.
 echo Preserve the full error and logs before attempting recovery.
)
pause
exit /b %RESULT%
