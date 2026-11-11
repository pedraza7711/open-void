@echo off
title Voz F5 para el VPS (no cierres esta ventana)
color 0B
rem Lo que antes hacia iniciar_servidor.bat con la voz, ahora que el servidor
rem esta en el VPS: arranca F5-TTS en este PC (si no esta ya) y se lo presta al
rem VPS por SSH en su 127.0.0.1:8000, el mismo sitio donde lo busca. Con esta
rem ventana abierta suenan el locutor de la radio, la IA de la nave y la torre;
rem al cerrarla, el juego sigue con la radio solo con musica.
rem Si la conexion se corta (wifi, reinicio del VPS), vuelve a conectar sola.
set /p MAQUINA=<"%~dp0despliegue\maquina.txt"
set /p LLAVE=<"%~dp0despliegue\llave.txt"

echo ============================================================
echo  VOZ F5 PARA EL SERVIDOR DEL VPS (%MAQUINA%)
echo ============================================================
echo.
curl -s -o nul -m 2 http://127.0.0.1:8000/health
if errorlevel 1 (
  if exist "D:\FASE8 VOICE\env\python.exe" (
    echo  Arrancando la voz del locutor [F5-TTS, puerto 8000]...
    start "F5-TTS locutor de la radio" /min /d "D:\FASE8 VOICE" "D:\FASE8 VOICE\env\python.exe" server.py
  ) else (
    echo  Aviso: no encuentro F5-TTS en D:\FASE8 VOICE. No hay voz que prestar.
    pause
    exit /b 1
  )
) else (
  echo  La voz del locutor [F5-TTS] ya esta en marcha.
)
echo.
echo  Prestando la voz al VPS. NO cierres esta ventana.
:conecta
ssh -N -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -i "%LLAVE%" -R 8000:127.0.0.1:8000 %MAQUINA%
echo  [%time%] Conexion con el VPS cortada; reintento en 10 s...
timeout /t 10 /nobreak >nul
goto conecta
