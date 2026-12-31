@echo off
setlocal
title LocalAI BAT Window Check
echo ============================================================
echo   LocalAI BAT Window Check
echo ============================================================
echo.
echo The batch file started successfully.
echo This window should remain open until you press a key.
echo.
pause
echo.
echo The first pause worked. The batch file is still running.
echo Press a key once more to close this test.
echo.
pause
endlocal
exit /b 0
