# Run RemoteTV in system tray (no console). Exit via tray icon.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$pyw = Join-Path $PSScriptRoot '.venv\Scripts\pythonw.exe'
if (-not (Test-Path $pyw)) {
    Write-Error "Missing $pyw`nRun .\setup.ps1 first to create the local venv."
}

Start-Process -FilePath $pyw -ArgumentList 'tray_app.py' -WorkingDirectory $PSScriptRoot -WindowStyle Hidden
Write-Host 'RemoteTV started in system tray (no window). Right-click tray icon → Exit to stop.'
