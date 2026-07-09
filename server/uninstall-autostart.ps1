# Remove RemoteTV from Windows Startup.
$ErrorActionPreference = 'Stop'
$startup = [Environment]::GetFolderPath('Startup')
$lnkPath = Join-Path $startup 'RemoteTV Server.lnk'
if (Test-Path $lnkPath) {
    Remove-Item -LiteralPath $lnkPath -Force
    Write-Host "Removed: $lnkPath" -ForegroundColor Green
} else {
    Write-Host "No Startup shortcut found (already off)."
}
