@echo off
setlocal
cd /d "%~dp0"
if not exist "%~dp0Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1" (
  echo Diagnostics are not installed. Extract the update ZIP into C:\LocalAI and run Apply_LocalAI_PipelineReliability_v0.10.0.bat first.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Launcher\Engine\Diagnostics\Test-PipelineReliability.ps1" -WorkspaceRoot "%~dp0"
echo.
echo Review the timestamped report folder shown above.
pause
