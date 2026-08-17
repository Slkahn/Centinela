@echo off
chcp 65001 >nul
title CENTINELA - Llavero de claves API
color 0A
cd /d "%~dp0"

wsl -e echo __WSL_OK__ 2>nul | findstr /c:"__WSL_OK__" >nul
if errorlevel 1 goto NOLISTO

set "LDIR="
for /f "usebackq delims=" %%i in (`wsl -e wslpath -a "%~dp0." 2^>nul`) do set "LDIR=%%i"
if not defined LDIR goto NOLISTO

echo.
echo   ==========================================================
echo      C E N T I N E L A   -   L L A V E R O
echo   ==========================================================
echo.
echo   Voy a abrir el archivo CLAVES.txt en el Bloc de notas.
echo   Pega tus claves API detras del = de cada linea, guarda
echo   (Ctrl+S) y CIERRA el Bloc de notas.
echo.
echo   Luego pulsa una tecla aqui para aplicarlas.
echo.
pause

start /wait notepad "%~dp0claves\CLAVES.txt"

echo.
echo   Aplicando las claves a todas las herramientas...
echo.
wsl -e bash -c "cd '%LDIR%/claves' && sed -i 's/\r$//' aplicar-claves.sh 2>/dev/null; chmod +x aplicar-claves.sh; bash aplicar-claves.sh"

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
