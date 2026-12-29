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
    [Parameter(Mandatory)][double[]]$PssMiB,
    [switch]$ComparePhysicalBudgets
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
        p95 = [Math]::Round($sorted[[int][Math]::Ceiling($sorted.Count * 0.95) - 1], 3)
        max = [Math]::Round($sorted[-1], 3)
    }
}

$result = [ordered]@{
    schemaVersion = 2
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
}
if ($ComparePhysicalBudgets) {
    $targets = switch ($DeviceCount) {
        317 { [ordered]@{ panMs = 32; zoomMs = 32; searchMs = 180; exportMs = 12000; totalPssMiB = 450 } }
        1000 { [ordered]@{ panMs = 46; zoomMs = 46; searchMs = 300; exportMs = 35000; totalPssMiB = 600 } }
    }
    if ($DeviceKind -ne 'physical') {
        $result.physicalBudget = [ordered]@{ status = 'unverified'; reason = 'physical device required' }
    } elseif ($null -eq $targets) {
        $result.physicalBudget = [ordered]@{ status = 'unverified'; reason = 'unsupported fixture size' }
    } else {
        $checks = [ordered]@{}
        $hadFailure = $false
        $hadGap = $false
        foreach ($metric in $targets.Keys) {
            $summary = $result[$metric]
            $stat = if ($metric -eq 'totalPssMiB') { 'max' } else { 'p95' }
            $measured = $summary[$stat]
            $state = if ($summary['count'] -lt 20) {
                $hadGap = $true
                'unverified'
            } elseif ($measured -gt $targets[$metric]) {
                $hadFailure = $true
                'exceeds target'
            } else { 'within target' }
            $checks[$metric] = [ordered]@{
                statistic = $stat
                measured = $measured
                target = $targets[$metric]
                status = $state
            }
        }
        $result.physicalBudget = [ordered]@{
            status = if ($hadFailure) { 'exceeds target' } elseif ($hadGap) { 'unverified' } else { 'within target' }
            checks = $checks
        }
    }
}
$result | ConvertTo-Json -Depth 6
