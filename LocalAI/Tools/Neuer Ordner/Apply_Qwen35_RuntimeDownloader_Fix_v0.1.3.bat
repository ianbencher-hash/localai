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
  copy /y "%DEST%\Download_Qwen35_InferenceRuntimes.ps1" "%DEST%\Download_Qwen35_InferenceRuntimes.ps1.pre-v0.1.3.bak" >nul
)
if exist "%DEST%\Test_PolyStrataSourceArchive.ps1" (
  copy /y "%DEST%\Test_PolyStrataSourceArchive.ps1" "%DEST%\Test_PolyStrataSourceArchive.ps1.pre-v0.1.3.bak" >nul
)
copy /y "%SOURCE%\Download_Qwen35_InferenceRuntimes.ps1" "%DEST%\Download_Qwen35_InferenceRuntimes.ps1" >nul || (echo Failed to install updated downloader.& pause & exit /b 4)
copy /y "%SOURCE%\Test_PolyStrataSourceArchive.ps1" "%DEST%\Test_PolyStrataSourceArchive.ps1" >nul || (echo Failed to install archive diagnostic.& pause & exit /b 5)
echo.
echo Updated Qwen runtime downloader to v0.1.3.
echo Rechecking the retained PolyStrata archive without downloading or modifying it...
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%DEST%\Test_PolyStrataSourceArchive.ps1" -WorkspaceRoot "%WORKSPACE_ROOT%"
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (
  echo The retained PolyStrata archive passed all pinned content checks.
  echo Run Download_Qwen35_InferenceRuntimes.bat again to retry extraction.
  echo The updated downloader now applies the same CRLF-to-LF rule after extraction.
) else (
  echo The archive still has a content mismatch or read error. It was not changed.
  echo Save or copy the complete diagnostic output.
)
pause
exit /b %RC%
