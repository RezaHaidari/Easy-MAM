@echo off
rem One-click build: Windows. Double-click it, or run it with options, e.g. build-windows.cmd -Mode debug
rem (see scripts\build_windows.ps1 for the options). The output goes to dist\windows.
setlocal
title Easy MAM build: Windows
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\build_windows.ps1" %*
set "rc=%ERRORLEVEL%"
echo.
if "%rc%"=="0" goto ok
echo BUILD FAILED (exit code %rc%). The error is above.
goto end
:ok
echo Done. Output: %~dp0dist\windows
:end
if not defined EMAI_NO_PAUSE pause
exit /b %rc%
