@echo off
title Mando de eventos - App de administracion
color 0E
echo ============================================================
echo  MANDO DE EVENTOS (http://127.0.0.1:8090)
echo ============================================================
echo.
if not defined NAVES_IA_BACKEND set NAVES_IA_BACKEND=llamacpp
if not defined LLAMACPP_URL set LLAMACPP_URL=http://127.0.0.1:8080
echo  La IA va por el llama-server local (%LLAMACPP_URL%).
echo  NAVES_IA_BACKEND=omniroute o anthropic cambia de motor. Sin el
echo  servidor arrancado se pueden crear eventos a mano.
echo.
cd /d "%~dp0admin"
if not exist node_modules (
  echo Instalando dependencias por primera vez...
  call npm install
)
start "" "http://127.0.0.1:8090"
node app.js
echo.
echo Presione cualquier tecla para cerrar esta ventana...
pause >nul
