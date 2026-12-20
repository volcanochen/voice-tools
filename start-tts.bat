@echo off
setlocal

rem ============================================================
rem  Voice Tools - local TTS service launcher
rem  Starts: speech.cpp serve (port 18765) + format proxy (port 18766)
rem  Used by: Read Aloud browser extension (API URL http://127.0.0.1:18766/v1)
rem ============================================================

rem  Speech.cpp is expected next to this repo: <repo>\speech.cpp\speech.exe
rem  (override here if you installed it elsewhere)
set "SPEECH_HOME=%~dp0speech.cpp"
set "SPEECH_EXE=%SPEECH_HOME%\speech.exe"
set "MODEL=qwen3-tts-1.7b"
set "SPEECH_PORT=18765"
set "PROXY_PORT=18766"
rem CORS origin of the Read Aloud Edge extension (change if you use the Chrome store version)
set "CORS_ORIGIN=chrome-extension://pnfonnnmfjnpfgagnklfaccicnnjcdkm"

echo [1/4] Checking dependencies...
if not exist "%SPEECH_EXE%" (
    echo   [ERROR] speech.exe not found at: %SPEECH_EXE%
    echo   Install speech.cpp first - see README.md section 3.
    pause
    exit /b 1
)
where python >nul 2>nul
if errorlevel 1 (
    echo   [ERROR] python not found in PATH.
    echo   Install Python 3.8+ first - see README.md section 3.
    pause
    exit /b 1
)
echo   OK: speech.exe and python found.

echo [2/4] Cleaning up old instances...
taskkill /F /IM speech.exe >nul 2>nul
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":%PROXY_PORT% " ^| findstr LISTENING') do taskkill /F /PID %%a >nul 2>nul
echo   done.

echo [3/4] Starting speech.cpp TTS server (model: %MODEL%, port: %SPEECH_PORT%)...
start "voice-tools: TTS server" cmd /k ""%SPEECH_EXE%" serve %MODEL% --port %SPEECH_PORT% --cors-origin %CORS_ORIGIN%"

echo [4/4] Starting format adapter proxy (port: %PROXY_PORT%)...
start "voice-tools: TTS proxy" cmd /k python "%~dp0tts_proxy.py" --port %PROXY_PORT% --upstream http://127.0.0.1:%SPEECH_PORT%

echo   waiting for services to warm up...
timeout /t 5 /nobreak >nul

echo.
echo ============================================================
for /f "delims=" %%h in ('curl -s -o NUL -w "%%{http_code}" http://127.0.0.1:%PROXY_PORT%/v1/models') do set "HEALTH=%%h"
if "%HEALTH%"=="200" (
    echo  [OK] Health check passed: http://127.0.0.1:%PROXY_PORT%/v1/models = 200
    echo  You can now use Read Aloud in your browser.
) else (
    echo  [WARN] Health check returned "%HEALTH%" - the first start may still be
    echo  loading the model. If it stays down, check the two new windows.
)
echo ============================================================
echo  (The two black windows must stay open. Run stop-tts.bat to quit.)
timeout /t 8 >nul
