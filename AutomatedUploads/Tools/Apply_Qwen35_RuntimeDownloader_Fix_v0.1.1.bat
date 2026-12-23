@echo off
setlocal
set "WORKSPACE_ROOT=C:\LocalAI"
set "SOURCE=%~dp0Payload\Tools\Qwen35RuntimeKit"
set "DEST=%WORKSPACE_ROOT%\Tools\Qwen35RuntimeKit"
if not exist "%WORKSPACE_ROOT%\Config\Launcher.json" (
  echo LocalAI workspace not found at "%WORKSPACE_ROOT%".
  echo Edit WORKSPACE_ROOT near the top of this BAT if your workspace is elsewhere.
  pause
  exit /b 2
)
if not exist "%SOURCE%\Download_Qwen35_InferenceRuntimes.ps1" (
  echo Patch payload missing: "%SOURCE%\Download_Qwen35_InferenceRuntimes.ps1"
  pause
  exit /b 3
)
if not exist "%DEST%" mkdir "%DEST%"
if exist "%DEST%\Download_Qwen35_InferenceRuntimes.ps1" (
  copy /y "%DEST%\Download_Qwen35_InferenceRuntimes.ps1" "%DEST%\Download_Qwen35_InferenceRuntimes.ps1.pre-v0.1.1.bak" >nul
)
copy /y "%SOURCE%\Download_Qwen35_InferenceRuntimes.ps1" "%DEST%\Download_Qwen35_InferenceRuntimes.ps1" >nul || (echo Failed to install updated downloader.& pause & exit /b 4)
copy /y "%SOURCE%\Test_PolyStrataSourceArchive.ps1" "%DEST%\Test_PolyStrataSourceArchive.ps1" >nul || (echo Failed to install archive diagnostic.& pause & exit /b 5)
echo.
echo Updated Qwen runtime downloader to v0.1.1.
echo Running a no-download diagnostic against the retained PolyStrata partial archive...
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%DEST%\Test_PolyStrataSourceArchive.ps1" -WorkspaceRoot "%WORKSPACE_ROOT%"
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (
  echo The existing PolyStrata source archive passed all pinned source-file checks.
  echo Run Download_Qwen35_InferenceRuntimes.bat again to promote and extract it.
) else (
  echo The diagnostic found a problem. The archive was not deleted or replaced.
  echo Save or copy the diagnostic output before requesting a further repair.
)
pause
exit /b %RC%
