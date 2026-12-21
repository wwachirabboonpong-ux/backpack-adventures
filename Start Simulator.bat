@echo off
setlocal
cd /d "%~dp0"
set "PATH=%USERPROFILE%\.rokit\bin;%USERPROFILE%\.aftman\bin;%PATH%"
node simulator\server.mjs --open
if errorlevel 1 pause
