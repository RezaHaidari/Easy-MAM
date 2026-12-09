@echo off
rem One-click build: Windows, Android and Linux. Double-click it, or run it with options, e.g. build-all.cmd -Targets windows,android
rem (see scripts\build_all.ps1 for the options). The output goes to dist.
setlocal
title Easy MAM build: Windows, Android and Linux
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\build_all.ps1" %*
set "rc=%ERRORLEVEL%"
echo.
if "%rc%"=="0" goto ok
echo BUILD FAILED (exit code %rc%). The error is above.
goto end
:ok
echo Done. Output: %~dp0dist
:end
if not defined EMAI_NO_PAUSE pause
exit /b %rc%
