@echo off
rem Uninstall Shabtab Home
rem Double-click this file. It asks for Administrator rights, then runs sarv-server.ps1 uninstall.
net session >nul 2>&1 || (powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'" & exit /b)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0sarv-server.ps1" uninstall
echo.
pause
