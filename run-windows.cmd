@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-windows.ps1"
set "code=%ERRORLEVEL%"
echo.
echo Exit code: %code%
pause
exit /b %code%
