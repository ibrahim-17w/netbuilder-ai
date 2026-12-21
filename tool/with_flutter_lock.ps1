<#
.SYNOPSIS
Runs one command while holding this working tree's Flutter lock.

.DESCRIPTION
Two Flutter commands in one working tree at the same time do not wait for
each other. The second one rewrites build\native_assets while the first still
has sqlite3.dll loaded, and the Flutter tool dies with

    PathAccessException: Deletion failed, path = '...\sqlite3.dll'

which is what every flutter_0N.log crash report in the repository root is.
It happens most when several agents or terminals share one checkout.

This wrapper takes an exclusive lock first and waits for it, so the second
command starts when the first has finished. Run every `flutter test`,
`flutter build` and `flutter run` through it when something else might be
using the same tree.

The lock lives under the user's temp folder, keyed by the repository path, so
`flutter clean` cannot delete it out from under a running command.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tool/with_flutter_lock.ps1 flutter test

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tool/with_flutter_lock.ps1 flutter build windows --release

To wait longer or shorter for the lock, set NETBUILDER_FLUTTER_LOCK_WAIT_SECONDS
(the default is an hour).
#>
# No param() block and no [CmdletBinding()] here, ON PURPOSE. A script with
# [CmdletBinding()] declares PowerShell's common parameters, and a token such
# as --debug, --verbose or --version on the command line was bound to one of
# them (-Debug, -Verbose) instead of being passed on. `flutter build apk
# --debug` through this wrapper therefore ran a RELEASE build, silently.
# Reading $args hands every token to the command exactly as it was typed.
$ErrorActionPreference = 'Stop'

$Command = if ($args.Count -gt 0) { [string]$args[0] } else { '' }
# Cast to [string[]] on purpose. A one-element result is unrolled to a plain
# string on assignment, and splatting that passed only its FIRST character:
# `with_flutter_lock.ps1 python script.py` ran `python s`.
$Arguments = [string[]]@()
if ($args.Count -gt 1) {
    $Arguments = [string[]]$args[1..($args.Count - 1)]
}
if ([string]::IsNullOrWhiteSpace($Command)) {
    Write-Host 'Usage: with_flutter_lock.ps1 <command> [arguments...]'
    exit 2
}
$WaitSeconds = 3600
if ($env:NETBUILDER_FLUTTER_LOCK_WAIT_SECONDS) {
    $WaitSeconds = [int]$env:NETBUILDER_FLUTTER_LOCK_WAIT_SECONDS
}

$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$KeyBytes = [Text.Encoding]::UTF8.GetBytes($Root.ToLowerInvariant())
$Key = -join ([Security.Cryptography.SHA256]::Create().ComputeHash($KeyBytes) |
    Select-Object -First 8 | ForEach-Object { $_.ToString('x2') })
$LockPath = Join-Path ([IO.Path]::GetTempPath()) "netbuilder-flutter-$Key.lock"

$Deadline = (Get-Date).AddSeconds($WaitSeconds)
$Stream = $null
$Waited = $false
while ($null -eq $Stream) {
    try {
        $Stream = [IO.File]::Open($LockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    } catch [IO.IOException] {
        if ((Get-Date) -gt $Deadline) {
            throw "Another Flutter command has held $LockPath for $WaitSeconds seconds."
        }
        if (-not $Waited) {
            Write-Host "Waiting for the Flutter command already running in $Root ..."
            $Waited = $true
        }
        Start-Sleep -Seconds 2
    }
}

try {
    & $Command @Arguments
    $Code = if ($null -eq $LASTEXITCODE) { 0 } else { $LASTEXITCODE }
} finally {
    $Stream.Dispose()
}
exit $Code
