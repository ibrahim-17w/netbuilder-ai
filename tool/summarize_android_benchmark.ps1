# Aggregate local-only Android benchmarks. Accepts measurements, not topology,
# activity logs, Android serials, IP addresses, file paths, or screenshots.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('physical','emulator')][string]$DeviceKind,
    [Parameter(Mandatory)][ValidateRange(1,1000)][int]$AndroidApi,
    [Parameter(Mandatory)][ValidateRange(1,2147483647)][int]$AppBuild,
    [Parameter(Mandatory)][ValidateRange(1,2147483647)][int]$DeviceCount,
    [Parameter(Mandatory)][double[]]$PanMs,
    [Parameter(Mandatory)][double[]]$ZoomMs,
    [Parameter(Mandatory)][double[]]$SearchMs,
    [Parameter(Mandatory)][double[]]$ExportMs,
    [Parameter(Mandatory)][double[]]$PssMiB
)

function Get-BenchmarkSummary([double[]]$Samples) {
    if ($Samples.Count -lt 5 -or $Samples.Count -gt 100) {
        throw 'Provide 5-100 measured samples per metric, after warm-up.'
    }
    foreach ($value in $Samples) {
        if ([double]::IsNaN($value) -or [double]::IsInfinity($value) -or $value -le 0) {
            throw 'Samples must be positive and finite.'
        }
    }
    $sorted = @($Samples | Sort-Object)
    $mid = [int][Math]::Floor($sorted.Count / 2)
    $median = if ($sorted.Count % 2) { $sorted[$mid] } else {
        ($sorted[$mid - 1] / 2) + ($sorted[$mid] / 2)
    }
    [ordered]@{
        count = $sorted.Count
        median = [Math]::Round($median, 3)
        max = [Math]::Round($sorted[-1], 3)
    }
}

[ordered]@{
    schemaVersion = 1
    provenance = 'manual measurements; not independently verified'
    deviceKind = $DeviceKind
    androidApi = $AndroidApi
    appBuild = $AppBuild
    topologyDeviceCount = $DeviceCount
    panMs = Get-BenchmarkSummary $PanMs
    zoomMs = Get-BenchmarkSummary $ZoomMs
    searchMs = Get-BenchmarkSummary $SearchMs
    exportMs = Get-BenchmarkSummary $ExportMs
    totalPssMiB = Get-BenchmarkSummary $PssMiB
} | ConvertTo-Json -Depth 4
