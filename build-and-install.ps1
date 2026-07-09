# Thin wrapper → flutter-android-sdk\build-and-install.ps1
param(
    [switch]$Mirror,
    [string]$Serial = '',
    [switch]$SkipBuild,
    [switch]$SkipScrcpy
)

$ErrorActionPreference = 'Stop'

$ProjectRoot = $PSScriptRoot
if (-not $ProjectRoot) { $ProjectRoot = (Get-Location).Path }

if (-not $env:FLUTTER_ROOT) {
    . (Join-Path $ProjectRoot 'activate.ps1')
}

$SdkRoot = if ($env:FLUTTER_ANDROID_SDK) { $env:FLUTTER_ANDROID_SDK } else { 'C:\tools\flutter-android-sdk' }
$script = Join-Path $SdkRoot 'build-and-install.ps1'
if (-not (Test-Path $script)) {
    Write-Error "SDK build script not found: $script"
}

$invoke = @{
    Project   = (Join-Path $ProjectRoot 'client')
    PackageId = 'com.remotetv.remotetv'
}
if ($Mirror) { $invoke.Mirror = $true }
if ($Serial) { $invoke.Serial = $Serial }
if ($SkipBuild) { $invoke.SkipBuild = $true }
if ($SkipScrcpy) { $invoke.SkipScrcpy = $true }

& $script @invoke
