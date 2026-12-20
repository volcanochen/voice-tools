@echo off
setlocal

rem ============================================================
rem  Voice Tools - Haru-4B real-time full-duplex conversation
rem  Microphone in / speaker out. WEAR HEADPHONES, otherwise the
rem  model hears its own voice through the mic.
rem
rem  NOTE: this loads Haru-4B in its own process (~5.6 GB). If the
rem  start-tts.bat server is also running Haru, total memory usage
rem  doubles - prefer the server's web Talk page instead, or stop
rem  the server first (stop-tts.bat).
rem ============================================================

set "SPEECH_EXE=%~dp0speech.cpp\speech.exe"
set "HARU_MODEL=haru-4b:q6_k"
set "LANGUAGE=zh"
rem  Character card passed to the model. Edit freely.
set "PERSONA=说话自然亲切的中文伙伴。"

if not exist "%SPEECH_EXE%" (
    echo [ERROR] speech.exe not found at: %SPEECH_EXE%
    pause
    exit /b 1
)

echo Starting Haru-4B (%HARU_MODEL%) - live conversation, language: %LANGUAGE%
echo Put on your headphones, then start talking. Ctrl+C to quit.
echo.
"%SPEECH_EXE%" talk %HARU_MODEL% --live --language %LANGUAGE% --persona "%PERSONA%"
