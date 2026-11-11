@echo off
rem Publica una version nueva del cliente para los beta testers.
rem Uso: publicar_beta.bat "notas opcionales de la version"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\publicar_beta.ps1" -Notas "%~1"
pause
