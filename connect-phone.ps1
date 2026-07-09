# Thin wrapper → flutter-android-sdk\connect-phone.ps1
param(
    [switch]$Mirror,
    [string]$Serial = '',
    [int]$Width = 1920,
    [int]$Height = 1080,
    [int]$Dpi = 520,
    [switch]$NoWait
)

$ErrorActionPreference = 'Stop'

$ProjectRoot = $PSScriptRoot
if (-not $ProjectRoot) { $ProjectRoot = (Get-Location).Path }

if (-not $env:ANDROID_HOME) {
    . (Join-Path $ProjectRoot 'activate.ps1')
}

$SdkRoot = if ($env:FLUTTER_ANDROID_SDK) { $env:FLUTTER_ANDROID_SDK } else { 'C:\tools\flutter-android-sdk' }
$script = Join-Path $SdkRoot 'connect-phone.ps1'
if (-not (Test-Path $script)) {
    Write-Error "SDK connect script not found: $script"
}

$invoke = @{
    Width  = $Width
    Height = $Height
    Dpi    = $Dpi
}
if ($Mirror) { $invoke.Mirror = $true }
if ($Serial) { $invoke.Serial = $Serial }
if ($NoWait) { $invoke.NoWait = $true }

& $script @invoke
