[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Payload,

    # Defaults to the per-user location. The override exists for the isolated
    # clean-install test; the shipped installer always uses LocalAppData and
    # never asks for administrator rights.
    [string]$InstallRoot = '',
    [switch]$NoLaunch,
    [switch]$NoShortcuts,
    [switch]$NoRegistry,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'

function Get-SafeInstallRoot([string]$Path) {
    $full = ([IO.Path]::GetFullPath($Path)).TrimEnd('\')
    $root = ([IO.Path]::GetPathRoot($full)).TrimEnd('\')
    # A test override must never turn an install or a -Purge uninstall into a
    # drive-root or UNC-share delete. The production path is always deeper.
    if ([string]::IsNullOrWhiteSpace($full) -or $full -eq $root -or
        $full.Length -lt 3) {
        throw "Refusing unsafe install root: $Path"
    }
    return $full
}

$target = if ($InstallRoot.Trim()) {
    Get-SafeInstallRoot $InstallRoot
} else {
    Get-SafeInstallRoot (Join-Path $env:LOCALAPPDATA 'NetBuilderAI')
}
$targetRoot = "$target\"
$appPath = Join-Path $target 'net_builder.exe'
$logPath = Join-Path $env:TEMP 'NetBuilderAI-installer.log'

$protected = @('config', 'data', 'output', 'logs', 'cache')
$parent = Split-Path -Parent $target
$stem = Split-Path -Leaf $target
$work = Join-Path $parent ('.' + $stem + '-installer-transaction')
$stage = Join-Path $work 'stage'
$previous = Join-Path $work 'previous'
$journal = Join-Path $work 'activate.json'
$owner = Join-Path $work 'owner.txt'
$commitMarker = Join-Path $work 'committed'
$lock = $null
$ownsTransaction = $false
$coreCommitted = $false

function Assert-OrdinaryPath([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Installation cannot use a redirected file or folder: $Path"
    }
}

function Resolve-ManagedFile([string]$Root, [string]$Relative) {
    $parts = $Relative.Replace('/', '\').Split('\')
    if (!$parts -or @($parts | Where-Object {
            [string]::IsNullOrWhiteSpace($_) -or $_ -in @('.', '..') -or
            $_.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
            $_ -match '[. ]$'
        }).Count -gt 0) {
        throw "Invalid file in installer payload: $Relative"
    }
    if (($protected -contains $parts[0]) -and
        $Relative.Replace('/', '\') -notin @('config\install.json', 'data\app.so', 'data\icudtl.dat') -and
        -not ($parts.Count -gt 2 -and $parts[0] -eq 'data' -and $parts[1] -eq 'flutter_assets')) {
        throw "Installer must not replace user data: $Relative"
    }
    $base = [IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
    $resolved = [IO.Path]::GetFullPath((Join-Path $Root ($parts -join '\')))
    if (-not $resolved.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Installer file lies outside its managed directory: $Relative"
    }
    $cursor = $Root
    Assert-OrdinaryPath $cursor
    foreach ($part in $parts) {
        $cursor = Join-Path $cursor $part
        Assert-OrdinaryPath $cursor
    }
    return $resolved
}

function Undo-Activation {
    if (-not (Test-Path -LiteralPath $journal -PathType Leaf)) { return }
    $record = Get-Content -LiteralPath $journal -Raw | ConvertFrom-Json
    if ($record.schema -ne 1 -or $record.target -ne $target -or -not $record.files) {
        throw 'Unrecognized install recovery record. Previous files were left intact.'
    }
    $entries = @($record.files)
    for ($i = $entries.Count - 1; $i -ge 0; $i--) {
        $entry = $entries[$i]
        if ($entry.hadPrevious -isnot [bool]) { throw 'Invalid release recovery record.' }
        $newFile = Resolve-ManagedFile $stage $entry.path
        $oldFile = Resolve-ManagedFile $previous $entry.path
        $active = Resolve-ManagedFile $target $entry.path
        $hasBackup = [IO.File]::Exists($oldFile)
        $wasMoved = -not [IO.File]::Exists($newFile)
        if ([IO.File]::Exists($active) -and $wasMoved -and ($hasBackup -or -not $entry.hadPrevious)) {
            New-Item -ItemType Directory -Path (Split-Path -Parent $newFile) -Force | Out-Null
            [IO.File]::Move($active, $newFile)
        }
        if ($hasBackup) {
            New-Item -ItemType Directory -Path (Split-Path -Parent $active) -Force | Out-Null
            [IO.File]::Move($oldFile, $active)
        }
    }
}

function Remove-Transaction {
    $expected = [IO.Path]::GetFullPath((Join-Path $parent ('.' + $stem + '-installer-transaction')))
    $actual = [IO.Path]::GetFullPath($work)
    if ($actual -ne $expected -or -not $actual.StartsWith(
            [IO.Path]::GetFullPath($parent).TrimEnd('\') + '\',
            [StringComparison]::OrdinalIgnoreCase)) { throw 'Refusing unsafe installer cleanup.' }
    Assert-OrdinaryPath $actual
    Assert-OrdinaryPath $owner
    if (Test-Path -LiteralPath $actual -PathType Container) {
        if (-not [IO.File]::Exists($owner) -or [IO.File]::ReadAllText($owner) -ne $target) {
            throw 'Unknown existing installer workspace. It was left untouched.'
        }
        Remove-Item -LiteralPath $actual -Recurse -Force
    }
}

function Write-InstallLog([string]$Message) {
    Add-Content -LiteralPath $logPath -Value ("{0:u} {1}" -f (Get-Date), $Message)
}

function Get-TargetProcesses {
    $matches = @()
    foreach ($process in (Get-Process -ErrorAction SilentlyContinue)) {
        $processPath = $null
        try { $processPath = $process.Path } catch { }
        if ($processPath -and $processPath.StartsWith($targetRoot, [StringComparison]::OrdinalIgnoreCase)) {
            $matches += $process
        }
    }
    return $matches
}

try {
    if (-not (Test-Path -LiteralPath $Payload -PathType Leaf)) {
        throw "The application payload was not found: $Payload"
    }

    Write-InstallLog "Starting installation from $Payload"

    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    Assert-OrdinaryPath $target
    $lockPath = Join-Path $parent ('.' + $stem + '-installer.lock')
    Assert-OrdinaryPath $lockPath
    $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    Assert-OrdinaryPath $work
    if (Test-Path -LiteralPath $work) {
        foreach ($entryPath in @($owner, $journal, $commitMarker, $stage, $previous)) {
            Assert-OrdinaryPath $entryPath
        }
        if (-not [IO.File]::Exists($owner) -or [IO.File]::ReadAllText($owner) -ne $target) {
            throw 'Unknown existing installer workspace. It was left untouched.'
        }
        if ((Test-Path -LiteralPath $journal) -and -not (Test-Path -LiteralPath $commitMarker)) {
            if (@(Get-TargetProcesses).Count) {
                throw 'Close NetBuilder AI and its local engine, then retry to recover the interrupted upgrade.'
            }
            Undo-Activation
            Write-InstallLog 'Recovered an interrupted upgrade before starting the new one.'
        }
        Remove-Transaction
    }
    New-Item -ItemType Directory -Path $work -ErrorAction Stop | Out-Null
    [IO.File]::WriteAllText($owner, $target)
    $ownsTransaction = $true
    New-Item -ItemType Directory -Path $stage, $previous -Force | Out-Null
    # The archive verifier authorizes only staged paths, never the installed tree.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead([IO.Path]::GetFullPath($Payload))
    try {
        if ($archive.Entries.Count -gt 30000) { throw 'The installer payload has too many entries.' }
        $expandedBytes = 0L
        $seen = @{}
        foreach ($entry in $archive.Entries) {
            if ([string]::IsNullOrEmpty($entry.Name)) { continue }
            $candidate = Resolve-ManagedFile $stage $entry.FullName
            if ($candidate -eq (Join-Path $stage 'config\install.json') -or $seen.ContainsKey($candidate)) {
                throw "Duplicate or reserved installer entry: $($entry.FullName)"
            }
            $seen[$candidate] = $true
            $expandedBytes += $entry.Length
            if ($expandedBytes -gt 4GB) { throw 'The installer payload is too large.' }
        }
    } finally {
        $archive.Dispose()
    }
    Expand-Archive -LiteralPath $Payload -DestinationPath $stage -Force
    $stagedApp = Join-Path $stage 'net_builder.exe'
    if (-not (Test-Path -LiteralPath $stagedApp -PathType Leaf)) {
        throw 'The staged payload does not contain net_builder.exe.'
    }


    # The bundle manifest is the version handshake. Refuse to install a
    # payload whose executable or engine does not match the hashes recorded
    # when the package was assembled; that is the difference between a broken
    # download and a mystery bug reported weeks later.
    $manifestPath = Join-Path $stage 'bundle-manifest.json'
    $manifest = $null
    $bundleManifestSha = ''
    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
        try {
            $manifest = Get-Content -LiteralPath $manifestPath -Raw |
                ConvertFrom-Json
        } catch {
            throw "bundle-manifest.json is unreadable: $($_.Exception.Message)"
        }
        $bundleManifestSha = (Get-FileHash -LiteralPath $manifestPath `
            -Algorithm SHA256).Hash.ToLowerInvariant()
        $manifestAppVersion = "$($manifest.appVersion)".Trim()
        $exeVersion = (Get-Item -LiteralPath $stagedApp).VersionInfo.ProductVersion
        if ($manifestAppVersion -and $exeVersion -and
            -not $exeVersion.StartsWith($manifestAppVersion,
                [StringComparison]::Ordinal)) {
            throw ("The payload manifest names app $manifestAppVersion, but " +
                "net_builder.exe reports $exeVersion.")
        }
        if ($manifest.files) {
            foreach ($entry in $manifest.files.PSObject.Properties) {
                $relative = $entry.Name.Replace('/', '\')
                $candidate = Resolve-ManagedFile $stage $relative
                if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
                    throw "The payload is incomplete: $relative is missing."
                }
                $actual = (Get-FileHash -LiteralPath $candidate `
                    -Algorithm SHA256).Hash.ToLowerInvariant()
                $expected = "$($entry.Value.sha256)".ToLowerInvariant()
                if ($actual -ne $expected) {
                    throw "The payload is corrupt: $relative has the wrong SHA256."
                }
            }
        }
        Write-InstallLog ("Bundle manifest matched: app $manifestAppVersion, " +
            "engine $($manifest.sidecarVersion).")
    } else {
        throw 'The staged installer is missing bundle-manifest.json.'
    }

    # Everything the app writes lives beside the install, so a recipient never
    # has to pick a folder or edit a path. Creating them here is what makes the
    # app work on first run without any manual setting.
    $dataRoot = Join-Path $target 'data'
    $folders = [ordered]@{
        config = Join-Path $target 'config'
        output = Join-Path $target 'output'
        logs   = Join-Path $target 'logs'
        cache  = Join-Path $target 'cache'
        data   = $dataRoot
    }


    # The uninstaller travels in the payload. Copy its command wrapper here
    # so the Start Menu and the HKCU uninstall entry have one stable target.
    $uninstaller = Join-Path $target 'uninstall.ps1'
    if (-not (Test-Path -LiteralPath (Join-Path $stage 'uninstall.ps1') -PathType Leaf)) {
        throw 'The payload is incomplete: uninstall.ps1 is missing.'
    }
    $uninstallCmd = Join-Path $stage 'uninstall.cmd'
    $uninstallCmdText = "@echo off`r`n" +
        'powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass ' +
        '-File "%~dp0uninstall.ps1" %*' + "`r`n"
    [IO.File]::WriteAllText($uninstallCmd, $uninstallCmdText,
        [Text.Encoding]::ASCII)

    # The app reads this on start and adopts these paths as its defaults.
    # Written fresh on every install, so a moved or renamed install can never
    # leave the app pointing at a folder that is gone.
    $installedAppVersion = (Get-Item -LiteralPath $stagedApp).VersionInfo.ProductVersion
    $installInfo = [ordered]@{
        schemaVersion        = 2
        installedAt          = (Get-Date).ToString('o')
        installRoot          = $target
        appVersion           = $installedAppVersion
        sidecarVersion       = if ($manifest) { "$($manifest.sidecarVersion)" } else { '' }
        sourceRevision       = if ($manifest) { "$($manifest.sourceRevision)" } else { '' }
        bundleManifestSha256 = $bundleManifestSha
        outputDir            = $folders.output
        logsDir              = $folders.logs
        cacheDir             = $folders.cache
        dataDir              = $folders.data
        engineBase           = 'http://127.0.0.1:5005'
    }
    $stagedConfig = Join-Path $stage 'config'
    New-Item -ItemType Directory -Path $stagedConfig -Force | Out-Null
    $installInfo | ConvertTo-Json |
        Set-Content -LiteralPath (Join-Path $stagedConfig 'install.json') -Encoding UTF8

    # A validated stage exists before asking the user to close the app. Do not
    # force-close an app that could be writing a lab or its saved history.
    $running = @(Get-TargetProcesses)
    if ($running.Count -gt 0) {
        throw 'Close NetBuilder AI and its local engine, then run this installer again.'
    }
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    foreach ($folder in $folders.Values) {
        Assert-OrdinaryPath $folder
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
    }
    $entries = @(Get-ChildItem -LiteralPath $stage -Recurse -File -Force | ForEach-Object {
        $relative = $_.FullName.Substring($stage.Length + 1)
        $active = Resolve-ManagedFile $target $relative
        if ([IO.Directory]::Exists($active)) { throw "File is blocked by a folder: $relative" }
        [ordered]@{ path = $relative; hadPrevious = [IO.File]::Exists($active) }
    })
    $journalTmp = Join-Path $work 'activate.tmp'
    $record = [ordered]@{ schema = 1; target = $target; files = $entries }
    $recordBytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Depth 4))
    $recordStream = [IO.File]::Open($journalTmp, 'CreateNew', 'Write', 'None')
    try {
        $recordStream.Write($recordBytes, 0, $recordBytes.Length)
        $recordStream.Flush($true)
    } finally {
        $recordStream.Dispose()
    }
    [IO.File]::Move($journalTmp, $journal)
    foreach ($entry in $entries) {
        $newFile = Resolve-ManagedFile $stage $entry.path
        $oldFile = Resolve-ManagedFile $previous $entry.path
        $active = Resolve-ManagedFile $target $entry.path
        New-Item -ItemType Directory -Path (Split-Path -Parent $active) -Force | Out-Null
        if ($entry.hadPrevious) {
            New-Item -ItemType Directory -Path (Split-Path -Parent $oldFile) -Force | Out-Null
            [IO.File]::Move($active, $oldFile)
        }
        [IO.File]::Move($newFile, $active)
    }
    [IO.File]::WriteAllText($commitMarker, 'verified payload installed')
    $coreCommitted = $true


    # The verified files are committed. These desktop conveniences cannot
    # make a completed file installation fail or invalidate the rollback.
    $optionalWarnings = @()
    try {
        if (-not $NoShortcuts) {
            $shell = New-Object -ComObject WScript.Shell
            $desktop = [Environment]::GetFolderPath('Desktop')
            $start = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
            New-Item -ItemType Directory -Force -Path $start | Out-Null
            foreach ($folder in @($desktop, $start)) {
                $shortcut = Join-Path $folder 'NetBuilder AI.lnk'
                $link = $shell.CreateShortcut($shortcut)
                $link.TargetPath = $appPath
                $link.WorkingDirectory = $target
                $link.Description = 'NetBuilder AI - local network lab builder'
                $link.Save()
            }
            $uninstallShortcut = Join-Path $start 'Uninstall NetBuilder AI.lnk'
            $uninstallLink = $shell.CreateShortcut($uninstallShortcut)
            $uninstallLink.TargetPath = Join-Path $env:SystemRoot `
                'System32\WindowsPowerShell\v1.0\powershell.exe'
            $uninstallLink.Arguments = (
                '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "' +
                $uninstaller + '"')
            $uninstallLink.WorkingDirectory = $target
            $uninstallLink.Description = 'Remove NetBuilder AI'
            $uninstallLink.Save()
        }
    } catch { $optionalWarnings += "Shortcuts could not be created: $($_.Exception.Message)" }
    try {
        if (-not $NoRegistry) {
            $registry = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\NetBuilderAI'
            New-Item -Path $registry -Force | Out-Null
            $sizeKb = [int](((Get-ChildItem -LiteralPath $target -Recurse -File |
                Measure-Object -Property Length -Sum).Sum) / 1KB)
            $displayVersion = if ($installedAppVersion) {
                $installedAppVersion
            } elseif ($manifest) {
                "$($manifest.appVersion)"
            } else {
                'unknown'
            }
            Set-ItemProperty -Path $registry -Name DisplayName `
                -Value 'NetBuilder AI'
            Set-ItemProperty -Path $registry -Name DisplayVersion `
                -Value $displayVersion
            Set-ItemProperty -Path $registry -Name Publisher `
                -Value 'NetBuilder AI'
            Set-ItemProperty -Path $registry -Name InstallLocation `
                -Value $target
            Set-ItemProperty -Path $registry -Name DisplayIcon `
                -Value "$appPath,0"
            Set-ItemProperty -Path $registry -Name UninstallString `
                -Value "powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File `"$uninstaller`""
            Set-ItemProperty -Path $registry -Name QuietUninstallString `
                -Value "powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File `"$uninstaller`" -Quiet"
            Set-ItemProperty -Path $registry -Name EstimatedSize -Value $sizeKb
            Set-ItemProperty -Path $registry -Name NoModify -Value 1
            Set-ItemProperty -Path $registry -Name NoRepair -Value 1
        }
    } catch { $optionalWarnings += "Windows uninstall entry could not be updated: $($_.Exception.Message)" }
    if (-not $NoLaunch) {
        try {
            Start-Process -FilePath $appPath -WorkingDirectory $target
            Write-InstallLog 'Asked Windows to launch application.'
        } catch {
            $optionalWarnings += "The app is installed but could not be started automatically. Open $appPath."
        }
    } else {
        Write-InstallLog 'Application launch skipped by request.'
    }
    foreach ($warning in $optionalWarnings) {
        Write-InstallLog "OPTIONAL STEP: $warning"
        Write-Warning $warning
    }
    if ($optionalWarnings.Count -gt 0 -and -not $Quiet) {
        try {
            Add-Type -AssemblyName PresentationFramework
            [System.Windows.MessageBox]::Show(
                "NetBuilder AI is installed. Some optional steps did not complete. Details: $logPath",
                'NetBuilder AI installer',
                [System.Windows.MessageBoxButton]::OK,
                [System.Windows.MessageBoxImage]::Warning
            ) | Out-Null
        } catch { }
    }
    exit 0
}
catch {
    $message = $_.Exception.Message
    if ($ownsTransaction -and -not $coreCommitted) {
        try { Undo-Activation }
        catch {
            $message += " Recovery incomplete; previous files were kept at $previous. " + $_.Exception.Message
            $ownsTransaction = $false
        }
    }
    Write-InstallLog "INSTALL FAILED: $message"
    if (-not $Quiet) {
        try {
            Add-Type -AssemblyName PresentationFramework
            [System.Windows.MessageBox]::Show(
                "NetBuilder AI could not be installed.`n`n$message`n`nLog: $logPath",
                'NetBuilder AI installer',
                [System.Windows.MessageBoxButton]::OK,
                [System.Windows.MessageBoxImage]::Error
            ) | Out-Null
        } catch { }
    }
    exit 1
}

finally {
    if ($ownsTransaction) {
        try { Remove-Transaction }
        catch { Write-InstallLog "Temporary installer stage was retained: $work" }
    }
    if ($lock) { $lock.Dispose() }
}