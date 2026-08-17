@echo off
chcp 65001 >nul
title CENTINELA - Instalador
color 0A
cd /d "%~dp0"

echo.
echo   ==========================================================
echo      C E N T I N E L A   -   I N S T A L A D O R
echo   ==========================================================
echo.

rem ==========================================================
rem  1. Existe el comando wsl?
rem ==========================================================
where wsl >nul 2>&1
if errorlevel 1 goto SINWSL

rem ==========================================================
rem  2. Hay una distro Linux REALMENTE funcionando?
rem     Buscamos una marca en la salida: es la unica forma fiable,
rem     porque wsl.exe devuelve codigos negativos que "errorlevel"
rem     no sabe detectar.
rem ==========================================================
echo   Comprobando Ubuntu...
wsl -e echo __WSL_OK__ 2>nul | findstr /c:"__WSL_OK__" >nul
if errorlevel 1 goto SINDISTRO
echo   [OK] Ubuntu responde correctamente.
echo.

rem ==========================================================
rem  3. Traducir la ruta de esta carpeta a formato Linux
rem ==========================================================
set "LDIR="
for /f "usebackq delims=" %%i in (`wsl -e wslpath -a "%~dp0." 2^>nul`) do set "LDIR=%%i"
if not defined LDIR goto ERRUTA
echo %LDIR%| findstr /b /c:"/" >nul
if errorlevel 1 goto ERRUTA

echo   Carpeta de trabajo: %LDIR%
echo.
echo   ----------------------------------------------------------
echo    Ahora Ubuntu te pedira TU CONTRASENA de Ubuntu.
echo    Al escribirla NO SE VE NADA en pantalla: es normal.
echo    Escribe y pulsa Enter.
echo   ----------------------------------------------------------
echo.
pause

wsl -e bash -c "cd '%LDIR%' && sed -i 's/\r$//' setup.sh osint.sh 2>/dev/null; chmod +x setup.sh osint.sh 2>/dev/null; bash setup.sh"

echo.
echo   ==========================================================
echo    Listo. Cierra esta ventana y abre  2-INVESTIGAR.bat
echo   ==========================================================
echo.
pause
exit /b 0

rem ==========================================================
:SINWSL
color 0E
echo.
echo   [!] Falta WSL (el motor de Linux para Windows).
echo.
echo   Lo instalo ahora. Windows te pedira permisos de
echo   administrador: acepta. Despues habra que REINICIAR.
echo.
pause
powershell -Command "Start-Process cmd -ArgumentList '/c wsl --install & echo. & echo Terminado. Pulsa una tecla y REINICIA el equipo. & pause' -Verb RunAs"
echo.
echo   Cuando acabe: REINICIA y vuelve a abrir 1-INSTALAR.bat
echo.
pause
exit /b 0

rem ==========================================================
:SINDISTRO
color 0E
echo.
echo   ----------------------------------------------------------
echo    Tienes WSL, pero te falta Ubuntu (la parte que trabaja).
echo    Eso es justo lo que fallaba antes. Lo instalo ahora.
echo   ----------------------------------------------------------
echo.
echo   Paso 1 de 2: actualizando el motor de WSL...
wsl --update
echo.
echo   Paso 2 de 2: instalando Ubuntu.
echo   Tarda varios minutos y descarga bastantes datos.
echo.
echo   IMPORTANTE - cuando termine se abrira una ventana de Ubuntu
echo   que te pedira:
echo.
echo      Enter new UNIX username:
echo         Escribe algo corto, en minusculas, sin espacios.
echo         Por ejemplo:  j
echo.
echo      New password:
echo         Inventate una contrasena y APUNTALA.
echo         Al escribirla NO SE VE NADA. Es normal. Enter.
echo         Te la pedira una segunda vez para confirmar.
echo.
echo   Cuando veas algo tipo  j@DESKTOP:~$  ya esta hecho.
echo.
pause
wsl --install -d Ubuntu
echo.
echo   ==========================================================
echo    Si Ubuntu ya te ha pedido usuario y contrasena:
echo       cierra esta ventana y vuelve a abrir 1-INSTALAR.bat
echo.
echo    Si te ha pedido REINICIAR:
echo       reinicia y luego abre 1-INSTALAR.bat otra vez
echo   ==========================================================
echo.
pause
exit /b 0

rem ==========================================================
:ERRUTA
color 0C
echo.
echo   [X] No he podido traducir la ruta de esta carpeta a Linux.
echo.
echo   Ruta actual: %~dp0
echo.
echo   Causa mas probable: la carpeta esta en OneDrive o en una
echo   unidad de red. Mueve estos archivos a  C:\OSINT  y repite.
echo.
pause
exit /b 1
