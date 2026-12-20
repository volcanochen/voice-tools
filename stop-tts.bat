@echo off
rem ============================================================
rem  Voice Tools - stop TTS service (speech.exe + proxy)
rem ============================================================

echo Stopping speech.exe...
taskkill /F /IM speech.exe >nul 2>nul && echo   stopped || echo   not running

echo Stopping TTS proxy (python on port 18766)...
set FOUND=0
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":18766 " ^| findstr LISTENING') do (
    set FOUND=1
    taskkill /F /PID %%a >nul 2>nul && echo   stopped PID %%a || echo   failed to stop PID %%a
)
if "%FOUND%"=="0" echo   not running

echo.
echo All voice-tools services stopped.
timeout /t 3 >nul
