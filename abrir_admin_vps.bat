@echo off
title Mando de eventos del VPS (no cierres esta ventana)
color 0E
rem Abre el mando de eventos del VPS (la partida de verdad) en el navegador.
rem
rem El mando corre en el VPS escuchando solo dentro de la maquina; esto lo trae
rem por SSH, cifrado, a http://127.0.0.1:8190 (no 8090: ese es el mando de
rem casa, iniciar_admin.bat, que trabaja sobre la partida de este PC).
rem
rem Mientras esta ventana siga abierta, ademas, el VPS usa el llama-server de
rem este PC para la IA del mando, si esta en marcha (LLAMA_PUERTO). La voz F5
rem va aparte: iniciar_voz_vps.bat.
if not defined LLAMA_PUERTO set LLAMA_PUERTO=8080
set /p MAQUINA=<"%~dp0despliegue\maquina.txt"
set /p LLAVE=<"%~dp0despliegue\llave.txt"

echo ============================================================
echo  MANDO DE EVENTOS DEL VPS  -  http://127.0.0.1:8190
echo ============================================================
echo  Servidor: %MAQUINA%
echo  llama-server de este PC (%LLAMA_PUERTO%) prestado al VPS para la IA del mando.
echo  NO cierres esta ventana mientras uses el mando.
echo.
start "" /min cmd /c "timeout /t 4 >nul & start http://127.0.0.1:8190"
ssh -N -o ServerAliveInterval=30 -o ExitOnForwardFailure=no -i "%LLAVE%" ^
  -L 8190:127.0.0.1:8090 ^
  -R 8081:127.0.0.1:%LLAMA_PUERTO% ^
  %MAQUINA%
echo.
echo La conexion con el VPS se ha cerrado.
pause
