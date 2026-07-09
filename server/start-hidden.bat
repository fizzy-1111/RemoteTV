@echo off
cd /d "%~dp0"

set "PYW=%~dp0.venv\Scripts\pythonw.exe"
if not exist "%PYW%" (
  echo Missing .venv — run setup.ps1 first.
  echo.
  pause
  exit /b 1
)

start "" "%PYW%" "%~dp0tray_app.py"
exit /b 0
