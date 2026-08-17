@echo off
chcp 65001 >nul
title CENTINELA - Investigar
color 0B
mode con: cols=100 lines=42
cd /d "%~dp0"

rem Comprobacion fiable por marca en la salida (wsl.exe devuelve
rem codigos negativos que "if errorlevel" no detecta)
wsl -e echo __WSL_OK__ 2>nul | findstr /c:"__WSL_OK__" >nul
if errorlevel 1 goto NOLISTO

set "LDIR="
for /f "usebackq delims=" %%i in (`wsl -e wslpath -a "%~dp0." 2^>nul`) do set "LDIR=%%i"
if not defined LDIR goto NOLISTO
echo %LDIR%| findstr /b /c:"/" >nul
if errorlevel 1 goto NOLISTO

wsl -e bash -c "cd '%LDIR%' && sed -i 's/\r$//' osint.sh 2>/dev/null; bash osint.sh"

echo.
pause
exit /b 0

:NOLISTO
color 0E
echo.
echo   [!] Ubuntu todavia no esta listo.
echo.
echo   Cierra esto y ejecuta primero  1-INSTALAR.bat
echo   Si ya lo hiciste y sigue igual, es que falta Ubuntu:
echo   el instalador te lo dira y lo pondra por ti.
echo.
pause
exit /b 1
