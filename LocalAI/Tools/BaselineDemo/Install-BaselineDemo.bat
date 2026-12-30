@echo off
setlocal
title LocalAI Baseline Qwen RPG Demo Installer
echo LocalAI Baseline Qwen RPG Demo
echo This installs seven allowlisted Qwen module files to C:\LocalAI by default.
echo It does not start a runtime, load a model, change WFP or modify Open WebUI or RAG.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-BaselineDemo.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" echo INSTALL FAILED with exit code %RC%.
pause
exit /b %RC%
