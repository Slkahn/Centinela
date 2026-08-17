@echo off
chcp 65001 >nul
title CENTINELA - Arreglar DNS de Ubuntu
color 0E
cd /d "%~dp0"

wsl -e echo __WSL_OK__ 2>nul | findstr /c:"__WSL_OK__" >nul
if errorlevel 1 goto NOLISTO

echo.
echo   ==========================================================
echo      A R R E G L A R   D N S   D E   U B U N T U
echo   ==========================================================
echo.
echo   El problema: Ubuntu se queda sin poder resolver nombres
echo   (github.com, google.com...), sobre todo con la VPN puesta.
echo   Cuando pasa, las herramientas fallan en silencio y no ves
echo   resultados de nada.
echo.
echo   La solucion: fijar DNS de Cloudflare (1.1.1.1) y Google
echo   (8.8.8.8) para que la VPN no los pueda tocar.
echo.
echo   Te pedira tu contrasena de Ubuntu (no se ve al escribir).
echo.
pause

rem 1) evitar que WSL regenere el DNS   2) DNS fijo   3) proteger el archivo
wsl -e bash -c "sudo bash -c 'printf \"[network]\ngenerateResolvConf=false\n\" > /etc/wsl.conf; rm -f /etc/resolv.conf; printf \"nameserver 1.1.1.1\nnameserver 8.8.8.8\n\" > /etc/resolv.conf; chattr +i /etc/resolv.conf 2>/dev/null; echo DNS-FIJADO'"

echo.
echo   Reiniciando Ubuntu para aplicar...
wsl --shutdown
timeout /t 4 >nul

echo.
echo   Comprobando que ahora SI resuelve nombres...
wsl -e bash -c "getent hosts api.github.com >/dev/null 2>&1 && echo '   [OK] Ubuntu ya resuelve nombres correctamente' || echo '   [!] Sigue sin resolver: revisa que la VPN permita red local'"

echo.
echo   ==========================================================
echo    Hecho. Con la VPN encendida, abre 2-INVESTIGAR.bat y
echo    escribe  vpn  para confirmar que sales por el tunel.
echo    Luego investiga un dominio: ahora si deberia dar datos.
echo   ==========================================================
echo.
echo   Nota: si algun dia quieres deshacerlo, dime y te paso el
echo   comando (es quitar el candado del archivo resolv.conf).
echo.
pause
exit /b 0

:NOLISTO
color 0C
echo.
echo   [!] Ubuntu no esta listo. Ejecuta antes 1-INSTALAR.bat
echo.
pause
exit /b 1
