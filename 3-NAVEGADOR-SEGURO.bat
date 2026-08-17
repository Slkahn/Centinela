@echo off
chcp 65001 >nul
title Navegador aislado de investigacion
color 0B
cd /d "%~dp0"

set "PF=%ProgramFiles%"
set "PF86=%ProgramFiles(x86)%"
set "PERFIL=%~dp0perfil-investigacion"

set "NAV="
if exist "%PF%\Google\Chrome\Application\chrome.exe"    set "NAV=%PF%\Google\Chrome\Application\chrome.exe"
if not defined NAV if exist "%PF86%\Google\Chrome\Application\chrome.exe"  set "NAV=%PF86%\Google\Chrome\Application\chrome.exe"
if not defined NAV if exist "%PF86%\Microsoft\Edge\Application\msedge.exe" set "NAV=%PF86%\Microsoft\Edge\Application\msedge.exe"
if not defined NAV if exist "%PF%\Microsoft\Edge\Application\msedge.exe"   set "NAV=%PF%\Microsoft\Edge\Application\msedge.exe"
if not defined NAV goto SINNAV

if not exist "%PERFIL%" mkdir "%PERFIL%"

echo.
echo   ==========================================================
echo      CENTINELA - N A V E G A D O R   A I S L A D O
echo   ==========================================================
echo.
echo   Esta ventana de navegador es SOLO para investigar.
echo.
echo    - No tiene tus cookies ni tus sesiones iniciadas
echo    - Tu Google, tu Instagram y tu correo NO se enteran
echo      de lo que miras aqui
echo    - El historial se queda en esta carpeta, aparte
echo.
echo   Regla de oro: NUNCA inicies sesion con tus cuentas
echo   personales en esta ventana. Si necesitas cuenta para
echo   algo, que sea una desechable creada para el caso.
echo.
echo   Recuerda: esto te separa del navegador personal, pero
echo   NO oculta tu IP. Para eso hace falta una VPN.
echo.
echo   ----------------------------------------------------------
echo   Abriendo el panel OSINT en el navegador aislado...
echo   ----------------------------------------------------------

start "" "%NAV%" --user-data-dir="%PERFIL%" --no-first-run --no-default-browser-check --new-window "file:///%~dp0osint-console.html"

timeout /t 3 >nul
exit /b 0

:SINNAV
color 0E
echo.
echo   [!] No he encontrado ni Chrome ni Edge instalados.
echo.
echo   Instala Google Chrome y vuelve a intentarlo, o abre
echo   osint-console.html a mano en una ventana de incognito.
echo.
pause
exit /b 1
