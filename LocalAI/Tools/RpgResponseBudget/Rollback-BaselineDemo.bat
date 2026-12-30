@echo off
setlocal
title LocalAI Qwen3.6 RPG Response Budget Rollback
echo LocalAI Qwen3.6 RPG Response Budget Rollback
echo This restores only files recorded by a RPG Response Budget installation transaction.
echo It refuses to overwrite files changed since installation.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Rollback-BaselineDemo.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" echo ROLLBACK FAILED with exit code %RC%.
pause
exit /b %RC%
