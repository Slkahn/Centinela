@echo off
chcp 65001 >nul
title Instalar el analista local
color 0A
cd /d "%~dp0"

wsl -e echo __WSL_OK__ 2>nul | findstr /c:"__WSL_OK__" >nul
if errorlevel 1 goto NOLISTO

set "LDIR="
for /f "usebackq delims=" %%i in (`wsl -e wslpath -a "%~dp0." 2^>nul`) do set "LDIR=%%i"
if not defined LDIR goto NOLISTO

echo.
echo   ==========================================================
echo      A N A L I S T A   L O C A L   -   instalacion
echo   ==========================================================
echo.
echo   Instala un modelo de IA que corre DENTRO de tu ordenador.
echo   Nada de lo que analice sale de tu equipo.
echo.
echo   Necesitas: unos 6 GB de disco libre y al menos 8 GB de RAM.
echo   Con 16 GB va comodo. La descarga tarda segun tu conexion.
echo.
pause

wsl -e bash -c "cd '%LDIR%/agente' && sed -i 's/\r$//' instalar-agente.sh agente.sh sistema.txt 2>/dev/null; chmod +x instalar-agente.sh agente.sh; bash instalar-agente.sh"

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
