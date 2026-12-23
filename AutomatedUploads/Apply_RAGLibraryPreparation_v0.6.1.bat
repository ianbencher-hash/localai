@echo off
setlocal
cd /d "%~dp0"
echo Applying LocalAI RAG Library Preparation v0.6.1 hotfix...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply_RAGLibraryPreparation_v0.6.1.ps1"
set "RESULT=%ERRORLEVEL%"
echo.
if not "%RESULT%"=="0" (
  echo Installation failed. Review the error above. Existing scripts were backed up before replacement.
) else (
  echo Installation completed successfully.
)
echo.
pause
exit /b %RESULT%
