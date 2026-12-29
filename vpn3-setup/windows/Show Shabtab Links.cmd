@echo off
rem Show Shabtab Links
rem Double-click this file. It asks for Administrator rights, then runs sarv-server.ps1 links -Show.
net session >nul 2>&1 || (powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'" & exit /b)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0sarv-server.ps1" links -Show
echo.
pause
