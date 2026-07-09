# Create server\.venv and install deps ONLY into that venv.
# Never installs packages into system / user Python.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$VenvDir = Join-Path $PSScriptRoot '.venv'
$VenvPython = Join-Path $VenvDir 'Scripts\python.exe'
$VenvPip = Join-Path $VenvDir 'Scripts\pip.exe'

function Find-BootstrapPython {
    $candidates = @(
        'C:\Users\Admin\AppData\Local\Programs\Python\Python311\python.exe',
        'C:\Users\Admin\AppData\Local\Programs\Python\Python310\python.exe',
        'C:\Python314\python.exe'
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { return $c }
    }
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

if (-not (Test-Path $VenvPython)) {
    $bootstrap = Find-BootstrapPython
    if (-not $bootstrap) {
        Write-Error 'No system Python found to create .venv. Install Python 3.10+ once, then re-run.'
    }
    Write-Host "Creating isolated venv with: $bootstrap"
    & $bootstrap -m venv $VenvDir
    if ($LASTEXITCODE -ne 0) { throw "Failed to create venv" }
} else {
    Write-Host "Using existing venv: $VenvDir"
}

if (-not (Test-Path $VenvPip)) {
    Write-Error "venv pip missing: $VenvPip"
}

Write-Host "Installing requirements into .venv only (not system Python)..."
& $VenvPython -m pip install --upgrade pip
& $VenvPython -m pip install -r (Join-Path $PSScriptRoot 'requirements.txt')

Write-Host ''
Write-Host 'Venv ready:' -ForegroundColor Green
Write-Host "  $VenvPython"
& $VenvPython -c "import fastapi, uvicorn, pydirectinput, pystray, PIL; print('imports ok')"
Write-Host ''
Write-Host 'Start with:'
Write-Host '  .\start.ps1              # console (debug)'
Write-Host '  start-hidden.vbs         # tray, no window — Exit from tray'
Write-Host '  .\install-autostart.ps1  # run at Windows sign-in'
