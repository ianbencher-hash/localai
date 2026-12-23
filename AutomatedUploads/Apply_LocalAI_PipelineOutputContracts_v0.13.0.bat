@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_LocalAI_PipelineOutputContracts_v0.13.0.ps1" %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (echo Installation failed with exit code %RC%. & pause)
exit /b %RC%
