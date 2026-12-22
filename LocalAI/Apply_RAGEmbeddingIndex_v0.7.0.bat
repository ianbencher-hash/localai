@echo off
setlocal
cd /d "%~dp0"
echo Installing LocalAI RAG Embedding and Indexing v0.7.0...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_RAGEmbeddingIndex_v0.7.0.ps1"
if errorlevel 1 (
  echo.
  echo Installation failed. Read the error above.
  pause
  exit /b 1
)
echo.
pause
endlocal
