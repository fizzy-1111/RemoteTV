# Add RemoteTV to Windows Startup (runs hidden in tray when you sign in).
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$vbs = Join-Path $PSScriptRoot 'start-hidden.vbs'
if (-not (Test-Path $vbs)) {
    Write-Error "Missing $vbs"
}
$pyw = Join-Path $PSScriptRoot '.venv\Scripts\pythonw.exe'
if (-not (Test-Path $pyw)) {
    Write-Error "Missing $pyw - run .\setup.ps1 first."
}

$startup = [Environment]::GetFolderPath('Startup')
$lnkPath = Join-Path $startup 'RemoteTV Server.lnk'

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($lnkPath)
$shortcut.TargetPath = $vbs
$shortcut.WorkingDirectory = $PSScriptRoot
$shortcut.WindowStyle = 7
$shortcut.Description = 'RemoteTV Server (system tray)'
$shortcut.Save()

Write-Host "Autostart ON:" -ForegroundColor Green
Write-Host "  $lnkPath"
Write-Host "RemoteTV will start in the tray after you sign in to Windows."
Write-Host "To remove: .\uninstall-autostart.ps1"
