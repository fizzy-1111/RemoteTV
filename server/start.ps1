# Run RemoteTV server using ONLY server\.venv (never system Python).
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$py = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
if (-not (Test-Path $py)) {
    Write-Error "Missing $py`nRun .\setup.ps1 first to create the local venv."
}

Write-Host "Python: $py"
& $py main.py
