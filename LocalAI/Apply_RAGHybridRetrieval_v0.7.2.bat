@echo off
setlocal
cd /d "%~dp0"
echo Installing LocalAI RAG Hybrid Retrieval v0.7.2...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_RAGHybridRetrieval_v0.7.2.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Read the error above.
  pause
  exit /b 1
)
echo.
pause
endlocal
