@echo off
setlocal
title LocalAI Qwen4 PLE Technical Gate
set "WORKSPACE=%~dp0..\..\.."
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run.ps1" -WorkspaceRoot "%WORKSPACE%"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" (
 echo.
 echo Qwen4 lifecycle exited with code %RESULT%.
 echo Preserve the full diagnostic and owner state before retrying.
)
pause
exit /b %RESULT%
