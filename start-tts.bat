@echo off
setlocal

rem ============================================================
rem  Voice Tools - local voice service launcher
rem  Starts: speech.cpp serve (port 18765) + format proxy (port 18766)
rem  One speech.exe process serves BOTH models:
rem    - Qwen3-TTS 1.7B  -> POST /v1/audio/speech (Read Aloud TTS)
rem    - Haru-4B Q6_K    -> web Talk page + /v1/dialogue (full-duplex chat)
rem  Used by: Read Aloud browser extension (API URL http://127.0.0.1:18766/v1)
rem ============================================================

rem  Speech.cpp is expected next to this repo: <repo>\speech.cpp\speech.exe
rem  (override here if you installed it elsewhere)
set "SPEECH_HOME=%~dp0speech.cpp"
set "SPEECH_EXE=%SPEECH_HOME%\speech.exe"

rem  ---- models served by the single speech.exe process ----
set "TTS_MODEL=qwen3-tts-1.7b"
rem  Haru-4B full-duplex dialogue (5.61 GB, ~5.6 GB VRAM/RAM together with TTS).
rem  Clear this value to serve TTS only:  set "HARU_MODEL="
set "HARU_MODEL=haru-4b:q6_k"
set "MODELS=%TTS_MODEL% %HARU_MODEL%"

set "SPEECH_PORT=18765"
set "PROXY_PORT=18766"
rem CORS origin of the Read Aloud Edge extension (change if you use the Chrome store version)
set "CORS_ORIGIN=chrome-extension://pnfonnnmfjnpfgagnklfaccicnnjcdkm"

echo [1/4] Checking dependencies...
if not exist "%SPEECH_EXE%" (
    echo   [ERROR] speech.exe not found at: %SPEECH_EXE%
    echo   Install speech.cpp first - see README.md section on dependencies.
    pause
    exit /b 1
)
where python >nul 2>nul
if errorlevel 1 (
    echo   [ERROR] python not found in PATH.
    echo   Install Python 3.8+ first - see README.md section on dependencies.
    pause
    exit /b 1
)
echo   OK: speech.exe and python found.

echo [2/4] Cleaning up old instances...
taskkill /F /IM speech.exe >nul 2>nul
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":%PROXY_PORT% " ^| findstr LISTENING') do taskkill /F /PID %%a >nul 2>nul
echo   done.

echo [3/4] Starting speech.cpp server (models: %MODELS%, port: %SPEECH_PORT%)...
start "voice-tools: speech server" cmd /k ""%SPEECH_EXE%" serve %MODELS% --port %SPEECH_PORT% --cors-origin %CORS_ORIGIN%"

echo [4/4] Starting format adapter proxy (port: %PROXY_PORT%)...
start "voice-tools: TTS proxy" cmd /k python "%~dp0tts_proxy.py" --port %PROXY_PORT% --upstream http://127.0.0.1:%SPEECH_PORT%

echo   waiting for services to warm up...
timeout /t 5 /nobreak >nul

echo.
echo ============================================================
for /f "delims=" %%h in ('curl -s -o NUL -w "%%{http_code}" http://127.0.0.1:%PROXY_PORT%/v1/models') do set "HEALTH=%%h"
if "%HEALTH%"=="200" (
    echo  [OK] Health check passed: http://127.0.0.1:%PROXY_PORT%/v1/models = 200
    echo  - Read Aloud extension: ready.
    echo  - Haru-4B Talk page:    http://127.0.0.1:%SPEECH_PORT%/  (Talk tab)
) else (
    echo  [WARN] Health check returned "%HEALTH%" - the first start may still be
    echo  loading the models. If it stays down, check the two new windows.
)
echo ============================================================
echo  (The two black windows must stay open. Run stop-tts.bat to quit.)
timeout /t 8 >nul
