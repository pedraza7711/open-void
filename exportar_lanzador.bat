@echo off
rem Genera build\OpenVoid\ (OpenVoid.exe, OpenVoid.pck y lanzador.cfg) y
rem build\OpenVoid.zip para repartir a los beta testers. Solo hace falta
rem repetirlo si cambias de version de Godot o tocas el propio lanzador; las
rem actualizaciones del juego van con publicar_beta.bat. Desde el 13/10/2026 usa
rem la plantilla de Godot 4.7.2 en DOBLE precision compilada en E:\godot_src
rem (E:\godot naves\plantillas_double, ver lanzador\export_presets.cfg): las
rem oficiales son de precision simple. Hasta el 31/10/2026 se llamaba NavesBeta.
set GODOT=E:\godot naves\Godot_v4.7.2-stable_win64.exe
if not exist "%~dp0build\OpenVoid" mkdir "%~dp0build\OpenVoid"
"%GODOT%" --headless --path "%~dp0lanzador" --export-release "Windows" "%~dp0build\OpenVoid\OpenVoid.exe"
if not exist "%~dp0build\OpenVoid\lanzador.cfg" copy "%~dp0lanzador\lanzador.cfg" "%~dp0build\OpenVoid\" >nul
powershell -NoProfile -Command "Compress-Archive -Force -Path '%~dp0build\OpenVoid' -DestinationPath '%~dp0build\OpenVoid.zip'"
echo.
echo Listo: build\OpenVoid\ y build\OpenVoid.zip  (revisa que lanzador.cfg lleve tu direccion publica antes de repartirlo)
pause
