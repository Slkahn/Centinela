@echo off
chcp 65001 >nul
title CENTINELA - Instalar SpiderFoot
color 0A
cd /d "%~dp0"

wsl -e echo __WSL_OK__ 2>nul | findstr /c:"__WSL_OK__" >nul
if errorlevel 1 goto NOLISTO

set "LDIR="
for /f "usebackq delims=" %%i in (`wsl -e wslpath -a "%~dp0." 2^>nul`) do set "LDIR=%%i"
if not defined LDIR goto NOLISTO

echo.
echo   ==========================================================
echo      S P I D E R F O O T   -   instalacion
echo   ==========================================================
echo.
echo   El automatizador OSINT con interfaz web. Encadena decenas
echo   de modulos solo y usa las claves API de tu CLAVES.txt.
echo.
echo   Te pedira tu contrasena de Ubuntu. Tarda unos minutos.
echo.
pause

wsl -e bash -c "cd '%LDIR%/agente' && sed -i 's/\r$//' instalar-spiderfoot.sh 2>/dev/null; chmod +x instalar-spiderfoot.sh; bash instalar-spiderfoot.sh"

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
