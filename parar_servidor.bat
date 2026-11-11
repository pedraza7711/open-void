@echo off
title Detener Servidor MMO
color 0C
echo ============================================================
echo  🛑 DETENIENDO SERVIDOR ESPACIAL Y LIBERANDO PUERTO 8080...
echo ============================================================
echo.
taskkill /F /IM node.exe >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    echo  [OK] El servidor de Node.js ha sido detenido con exito.
) else (
    echo  [INFO] No habia ningun servidor de Node.js ejecutandose en segundo plano.
)
echo.
timeout /t 3 >nul
