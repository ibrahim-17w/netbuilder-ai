<#
.SYNOPSIS
  Fail if an APK is debug-signed (or unsigned/unverifiable).

.DESCRIPTION
  Local release builds fall back to the debug signing config when
  android/key.properties is absent (see android/app/build.gradle.kts).
  A debug-signed APK cannot be updated in place once a real release
  key exists, so a distributable build must be caught here, not by a
  tester. Uses apksigner from the newest installed Android SDK
  build-tools and checks the signer certificate DN.

.PARAMETER ApkPath
  One or more APK files to verify. Defaults to dist/*.apk when omitted.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File packaging\verify_apk_signing.ps1
  powershell -ExecutionPolicy Bypass -File packaging\verify_apk_signing.ps1 dist\NetBuilderAI-Android-1.2.2+6-release.apk
#>
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ApkPath
)

$ErrorActionPreference = 'Stop'

function Find-ApkSigner {
    $candidates = @()
    if ($env:ANDROID_HOME) { $candidates += Join-Path $env:ANDROID_HOME 'build-tools' }
    if ($env:ANDROID_SDK_ROOT) { $candidates += Join-Path $env:ANDROID_SDK_ROOT 'build-tools' }
    $candidates += Join-Path $env:LOCALAPPDATA 'Android\Sdk\build-tools'
    foreach ($root in $candidates) {
        if (-not (Test-Path $root)) { continue }
        $found = Get-ChildItem $root -Directory |
            Sort-Object Name -Descending |
            ForEach-Object { Join-Path $_.FullName 'apksigner.bat' } |
            Where-Object { Test-Path $_ } |
            Select-Object -First 1
        if ($found) { return $found }
    }
    throw "apksigner.bat not found under any Android SDK build-tools directory. Set ANDROID_HOME."
}

if (-not $ApkPath -or $ApkPath.Count -eq 0) {
    $ApkPath = Get-ChildItem (Join-Path $PSScriptRoot '..\dist\*.apk') |
        Select-Object -ExpandProperty FullName
}
if (-not $ApkPath) { throw 'No APK path given and none found in dist/.' }

$apksigner = Find-ApkSigner
$failed = $false
foreach ($apk in $ApkPath) {
    if (-not (Test-Path $apk)) {
        Write-Host "MISSING  $apk" -ForegroundColor Red
        $failed = $true
        continue
    }
    $output = & $apksigner verify --print-certs $apk 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "UNVERIFIED (apksigner failed)  $apk" -ForegroundColor Red
        $output | ForEach-Object { Write-Host "  $_" }
        $failed = $true
        continue
    }
    $signer = ($output | Select-String 'certificate DN:' | Select-Object -First 1).Line
    if (-not $signer) {
        Write-Host "UNVERIFIABLE (no signer DN in apksigner output)  $apk" -ForegroundColor Red
        $failed = $true
    } elseif ($signer -match 'Android Debug') {
        Write-Host "DEBUG-SIGNED  $apk" -ForegroundColor Red
        Write-Host "  $signer"
        $failed = $true
    } else {
        Write-Host "RELEASE-SIGNED  $apk" -ForegroundColor Green
        if ($signer) { Write-Host "  $signer" }
    }
}
if ($failed) {
    throw 'At least one APK is debug-signed or unverifiable. Provision android/key.properties with the release keystore (see packaging/README.md) and rebuild.'
}
Write-Host 'All APKs are release-signed.'
