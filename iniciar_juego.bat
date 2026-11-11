@echo off
title Cliente MMO Espacial 3D - Godot 4
color 0A
echo ============================================================
echo  🛸 INICIANDO CLIENTE DEL JUEGO EN GODOT 4...
echo ============================================================
echo.
start "" "E:\godot naves\Godot_v4.7.2-stable_win64.exe" --path "%~dp0client"
echo [OK] Cliente lanzado. ¡Buena suerte en el cosmos, Comandante!
timeout /t 3 >nul
