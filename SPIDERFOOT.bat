@echo off
chcp 65001 >nul
title CENTINELA - SpiderFoot
color 0D
cd /d "%~dp0"

wsl -e echo __WSL_OK__ 2>nul | findstr /c:"__WSL_OK__" >nul
if errorlevel 1 goto NOLISTO

echo.
echo   ==========================================================
echo      S P I D E R F O O T
echo   ==========================================================
echo.
echo   Arrancando el servidor... cuando veas que esta listo,
echo   se abrira solo en tu navegador.
echo.
echo   Para PARARLO: cierra esta ventana.
echo   ----------------------------------------------------------
echo.

rem arranca spiderfoot en segundo plano y abre el navegador
start "" http://127.0.0.1:5001
wsl -e bash -c "cd $HOME/spiderfoot && python3 ./sf.py -l 127.0.0.1:5001"

echo.
echo   SpiderFoot se ha detenido.
pause
exit /b 0

:NOLISTO
color 0E
echo.
echo   [!] Ubuntu no esta listo. Ejecuta antes 1-INSTALAR.bat
echo   Y para instalar SpiderFoot: INSTALAR-SPIDERFOOT.bat
echo.
pause
exit /b 1
