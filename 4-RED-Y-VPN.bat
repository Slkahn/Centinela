@echo off
chcp 65001 >nul
title Arreglar la red de Ubuntu con la VPN
color 0E
cd /d "%~dp0"

set "CFG=%USERPROFILE%\.wslconfig"

echo.
echo   ==========================================================
echo      R E D   D E   U B U N T U   +   V P N
echo   ==========================================================
echo.
echo   El problema:
echo   Ubuntu (WSL) usa una tarjeta de red virtual propia. Con una
echo   VPN encendida, Windows va por el tunel pero Ubuntu puede
echo   quedarse fuera, o quedarse sin internet del todo.
echo.
echo   Si Ubuntu NO va por la VPN, tus herramientas salen por tu
echo   IP real aunque el navegador este protegido.
echo.
echo   La solucion: modo espejo. Ubuntu deja de tener red propia
echo   y usa exactamente la misma que Windows, VPN incluida.
echo.
echo   ----------------------------------------------------------
echo     [1]  Activar modo espejo   (recomendado)
echo     [2]  Volver al modo normal (deshacer)
echo     [3]  Ver la configuracion actual
echo     [4]  Salir
echo   ----------------------------------------------------------
echo.
set /p OP=  Elige una opcion [1-4]:

if "%OP%"=="1" goto ESPEJO
if "%OP%"=="2" goto NORMAL
if "%OP%"=="3" goto VER
goto FIN

rem ==========================================================
:ESPEJO
echo.
if exist "%CFG%" (
  copy /y "%CFG%" "%CFG%.backup" >nul
  echo   [i] Tu configuracion anterior guardada en .wslconfig.backup
)
(
echo [wsl2]
echo networkingMode=mirrored
echo dnsTunneling=true
echo autoProxy=true
echo firewall=true
) > "%CFG%"
echo   [OK] Configuracion escrita en %CFG%
echo.
echo   Reiniciando Ubuntu...
wsl --shutdown
timeout /t 4 >nul
echo   [OK] Hecho.
echo.
echo   ----------------------------------------------------------
echo    IMPORTANTE - el modo espejo necesita Windows 11 y una
echo    version reciente de WSL. Si no lo soporta, lo ignorara
echo    sin romper nada, pero seguiras igual: en ese caso usa
echo    la opcion 2 y mira las alternativas de abajo.
echo.
echo    AHORA COMPRUEBALO:
echo      1. Asegurate de que la VPN sigue encendida
echo      2. Abre 2-INVESTIGAR.bat
echo      3. Escribe:  vpn
echo      4. Debe salir en VERDE con el nombre de tu VPN
echo   ----------------------------------------------------------
echo.
echo   Si sigue en amarillo o sin conexion, en la app de Mullvad
echo   activa "Compartir red local" (Local network sharing), que
echo   esta en Ajustes - Ajustes de VPN.
echo.
pause
goto FIN

rem ==========================================================
:NORMAL
echo.
if exist "%CFG%.backup" (
  copy /y "%CFG%.backup" "%CFG%" >nul
  echo   [OK] Restaurada tu configuracion anterior.
) else (
  if exist "%CFG%" del "%CFG%"
  echo   [OK] Configuracion eliminada. Ubuntu vuelve al modo por defecto.
)
echo.
echo   Reiniciando Ubuntu...
wsl --shutdown
timeout /t 4 >nul
echo   [OK] Hecho.
echo.
pause
goto FIN

rem ==========================================================
:VER
echo.
echo   ----------------------------------------------------------
if exist "%CFG%" (
  type "%CFG%"
) else (
  echo   No hay archivo .wslconfig: Ubuntu esta en modo por defecto.
)
echo   ----------------------------------------------------------
echo.
echo   Version de WSL instalada:
wsl --version
echo.
pause
goto FIN

:FIN
exit /b 0
