@echo off
rem One-click build: Android. Double-click it, or run it with options, e.g. build-android.cmd -Mode debug
rem (see scripts\build_android.ps1 for the options). The output goes to dist\android.
setlocal
title Easy MAM build: Android
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\build_android.ps1" %*
set "rc=%ERRORLEVEL%"
echo.
if "%rc%"=="0" goto ok
echo BUILD FAILED (exit code %rc%). The error is above.
goto end
:ok
echo Done. Output: %~dp0dist\android
:end
if not defined EMAI_NO_PAUSE pause
exit /b %rc%
