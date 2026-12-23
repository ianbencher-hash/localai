@echo off
setlocal
cd /d "%~dp0"
set "PS=powershell.exe"
if exist "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_PipelineCountHotfix_v0.5.1.ps1"
if errorlevel 1 (
  echo.
  echo Hotfix installation failed. Read the error above.
  pause
  exit /b 1
)
echo.
pause
endlocal
