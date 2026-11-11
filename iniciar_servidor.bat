@echo off
title Servidor MMO Espacial 3D - Red & Persistencia
color 0B
echo ============================================================
echo  🚀 INICIANDO SERVIDOR MMO ESPACIAL 3D (ws://localhost:8080)
echo ============================================================
echo.
rem La voz del locutor de la radio (F5-TTS). Si no esta en marcha, se
rem arranca minimizada; sin ella la radio sigue, pero solo con musica.
curl -s -o nul -m 2 http://127.0.0.1:8000/health
if errorlevel 1 (
  if exist "D:\FASE8 VOICE\env\python.exe" (
    echo  Arrancando la voz del locutor [F5-TTS, puerto 8000]...
    start "F5-TTS locutor de la radio" /min /d "D:\FASE8 VOICE" "D:\FASE8 VOICE\env\python.exe" server.py
  ) else (
    echo  Aviso: no encuentro F5-TTS en D:\FASE8 VOICE. La radio sonara sin locutor.
  )
) else (
  echo  La voz del locutor [F5-TTS] ya esta en marcha.
)
echo.
cd /d "%~dp0server"
node server.js
echo.
echo Presione cualquier tecla para cerrar esta ventana...
pause >nul
