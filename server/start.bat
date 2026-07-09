@echo off
cd /d "%~dp0"

set "PY=%~dp0.venv\Scripts\python.exe"
if not exist "%PY%" (
  echo Missing .venv — run setup.ps1 first.
  echo.
  pause
  exit /b 1
)

echo Starting RemoteTV server...
"%PY%" main.py
pause
