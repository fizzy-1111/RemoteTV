# RemoteTV — activate shared Flutter/Android SDK + scrcpy helpers
# Usage:  . .\activate.ps1

$ErrorActionPreference = 'Stop'

$ProjectRoot = $PSScriptRoot
if (-not $ProjectRoot) { $ProjectRoot = (Get-Location).Path }

$SdkRoot = if ($env:FLUTTER_ANDROID_SDK -and (Test-Path $env:FLUTTER_ANDROID_SDK)) {
    $env:FLUTTER_ANDROID_SDK
} elseif (Test-Path 'C:\tools\flutter-android-sdk\activate.ps1') {
    'C:\tools\flutter-android-sdk'
} else {
    $null
}

if (-not $SdkRoot) {
    Write-Error @"
flutter-android-sdk not found.
Clone/setup it (e.g. C:\tools\flutter-android-sdk), run .\setup-sdk.ps1 there,
or set FLUTTER_ANDROID_SDK to that path.
"@
}

. (Join-Path $SdkRoot 'activate.ps1')

$env:REMOTETV_ROOT = $ProjectRoot
$env:FLUTTER_PROJECT = Join-Path $ProjectRoot 'client'
$env:FLUTTER_PACKAGE_ID = 'com.remotetv.remotetv'

$ScrcpyHome = 'C:\tools\scrcpy-win64-v4.0\scrcpy-win64-v4.0'
if (Test-Path $ScrcpyHome) {
    $env:SCRCPY_HOME = $ScrcpyHome
    if ($env:Path -notlike "*$ScrcpyHome*") {
        $env:Path = "$ScrcpyHome;$env:Path"
    }
}

Write-Host '  RemoteTV defaults set' -ForegroundColor Green
Write-Host "  Project : $env:FLUTTER_PROJECT"
Write-Host "  Package : $env:FLUTTER_PACKAGE_ID"
Write-Host "  SDK     : $SdkRoot"
Write-Host ''
Write-Host '  Build   : .\build-and-install.ps1'
Write-Host '  Phone   : .\connect-phone.ps1'
Write-Host ''
