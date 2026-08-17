@echo off
chcp 65001 >nul
title CENTINELA - Mapa de conexiones
color 0B
mode con: cols=100 lines=40
cd /d "%~dp0"

wsl -e echo __WSL_OK__ 2>nul | findstr /c:"__WSL_OK__" >nul
if errorlevel 1 goto NOLISTO

set "LDIR="
for /f "usebackq delims=" %%i in (`wsl -e wslpath -a "%~dp0." 2^>nul`) do set "LDIR=%%i"
if not defined LDIR goto NOLISTO

wsl -e bash -c "cd '%LDIR%/agente' && sed -i 's/\r$//' mapa.sh 2>/dev/null; bash mapa.sh"

echo.
pause
exit /b 0

:NOLISTO
color 0E
echo.
echo   [!] Ubuntu no esta listo. Ejecuta antes 1-INSTALAR.bat
echo.
pause
exit /b 1
