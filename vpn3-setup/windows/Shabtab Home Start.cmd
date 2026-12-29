@echo off
rem Shabtab Home Start
rem Double-click this file. It asks for Administrator rights, then runs sarv-server.ps1 start.
net session >nul 2>&1 || (powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'" & exit /b)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0sarv-server.ps1" start
echo.
pause
