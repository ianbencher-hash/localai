@echo off
setlocal
cd /d "%~dp0"
echo Installing LocalAI RAG Library Preparation v0.6.0...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_RAGLibraryPreparation_v0.6.0.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Review the error above.
  pause
  exit /b 1
)
echo.
echo Installation completed.
pause
endlocal
