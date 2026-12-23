@echo off
setlocal

REM Creates the proposed LocalAI workspace on C:.
REM Safe to run more than once: it creates missing folders only.
REM It does not move, delete, overwrite, or install anything.

set "ROOT=C:\LocalAI"
set "CREATE_FAILED=0"

echo.
echo ================================================
echo   LocalAI workspace folder setup
echo ================================================
echo.
echo Target: %ROOT%
echo This script creates folders only. Existing files are left untouched.
echo.

call :MakeDir "%ROOT%"
if errorlevel 1 goto :Failed

REM Applications: move portable/extracted application folders here after review.
call :MakeDir "%ROOT%\Applications\KoboldCpp"
call :MakeDir "%ROOT%\Applications\OpenWebUI"
call :MakeDir "%ROOT%\Applications\AnythingLLM"
call :MakeDir "%ROOT%\Applications\Strata"
call :MakeDir "%ROOT%\Applications\Other"

REM Models: keep model files separate from application files.
call :MakeDir "%ROOT%\Models\GGUF"
call :MakeDir "%ROOT%\Models\VisionProjectors"
call :MakeDir "%ROOT%\Models\Embeddings"
call :MakeDir "%ROOT%\Models\Rerankers"
call :MakeDir "%ROOT%\Models\Other"

REM Launcher: the future master menu discovers modules by their manifests.
call :MakeDir "%ROOT%\Launcher\Core"
call :MakeDir "%ROOT%\Launcher\Modules\KoboldCpp"
call :MakeDir "%ROOT%\Launcher\Modules\OpenWebUI"
call :MakeDir "%ROOT%\Launcher\Modules\AnythingLLM"
call :MakeDir "%ROOT%\Launcher\Modules\Strata"
call :MakeDir "%ROOT%\Launcher\Modules\PersonalInformationAssistant"
call :MakeDir "%ROOT%\Launcher\Profiles"

REM Main information-assistant project.
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Config"
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Modules\Weather"
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Modules\RSS"
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Modules\CommunityMonitor"
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Data"
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Reports\Weather"
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Reports\RSS"
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Reports\CommunityMonitor"
call :MakeDir "%ROOT%\Projects\PersonalInformationAssistant\Reports\Combined"

REM Shared configuration and model-specific profiles.
call :MakeDir "%ROOT%\Config\Applications"
call :MakeDir "%ROOT%\Config\ModelProfiles"
call :MakeDir "%ROOT%\Config\Paths"

REM Temporary/operational data. The long-term RAG library stays elsewhere.
call :MakeDir "%ROOT%\Data\Staging"
call :MakeDir "%ROOT%\Data\Cache"
call :MakeDir "%ROOT%\Data\Exports\RAG"
call :MakeDir "%ROOT%\Logs"
call :MakeDir "%ROOT%\Inventory"
call :MakeDir "%ROOT%\Backups"
call :MakeDir "%ROOT%\Documentation"
call :MakeDir "%ROOT%\Temp"

if "%CREATE_FAILED%"=="1" goto :Failed

REM Create a starter path configuration only if it does not already exist.
if not exist "%ROOT%\Config\Paths\paths.ini" (
    > "%ROOT%\Config\Paths\paths.ini" echo [Paths]
    >> "%ROOT%\Config\Paths\paths.ini" echo Workspace=C:\LocalAI
    >> "%ROOT%\Config\Paths\paths.ini" echo Applications=C:\LocalAI\Applications
    >> "%ROOT%\Config\Paths\paths.ini" echo Models=C:\LocalAI\Models
    >> "%ROOT%\Config\Paths\paths.ini" echo ModelProfiles=C:\LocalAI\Config\ModelProfiles
    >> "%ROOT%\Config\Paths\paths.ini" echo RAGRoot=C:\RAG
    >> "%ROOT%\Config\Paths\paths.ini" echo ; Update RAGRoot to E:\RAG after you move the existing library.
)

REM Create a folder map once; do not overwrite user edits.
if not exist "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" (
    > "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo LocalAI workspace - folder guide
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Applications: extracted/portable applications and their supporting files.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Models: GGUF files, vision projectors, embeddings and rerankers.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Launcher: future discovery-based launcher and per-component module folders.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Projects: project-specific source, configuration, data and reports.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Config: shared paths and model-specific profiles.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Data: temporary staging, cache and export files only.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Inventory: generated software, model and folder inventories.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Logs: application and project logs.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Keep the long-term RAG library outside this workspace. Its current path is C:\RAG; update Config\Paths\paths.ini when it moves to E:\RAG.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo.
    >> "%ROOT%\Documentation\FOLDER_STRUCTURE.txt" echo Launcher modules will only be discoverable once their folder contains a valid module manifest. Empty folders here are placeholders.
)

echo.
echo Setup complete.
echo Created or verified the folder structure at:
echo   %ROOT%
echo.
echo No software or model files have been moved or modified.
echo Keep your existing RAG library at C:\RAG for now; its path is recorded in paths.ini.
echo.
pause
exit /b 0

:MakeDir
if not exist "%~1" (
    md "%~1" 2>nul
    if errorlevel 1 (
        echo ERROR: Could not create "%~1"
        set "CREATE_FAILED=1"
        exit /b 1
    )
)
exit /b 0

:Failed
echo.
echo Setup could not complete. Check permissions for C:\ and try again.
echo No existing files have been deleted or overwritten.
echo.
pause
exit /b 1
