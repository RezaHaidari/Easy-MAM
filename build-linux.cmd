@echo off
rem One-click build: Linux (Docker). Double-click it, or run it with options, e.g. build-linux.cmd -Mode debug
rem (see scripts\build_linux.ps1 for the options). The output goes to dist\linux.
setlocal
title Easy MAM build: Linux (Docker)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\build_linux.ps1" %*
set "rc=%ERRORLEVEL%"
echo.
if "%rc%"=="0" goto ok
echo BUILD FAILED (exit code %rc%). The error is above.
goto end
:ok
echo Done. Output: %~dp0dist\linux
:end
if not defined EMAI_NO_PAUSE pause
exit /b %rc%
