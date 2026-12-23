@echo off
setlocal
cd /d "%~dp0"
echo LocalAI Runtime Process-Tree Hotfix v0.5.2
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_RuntimeTreeHotfix_v0.5.2.ps1"
if errorlevel 1 (
  echo.
  echo Update failed. Review the message above.
  pause
  exit /b 1
)
echo.
pause
