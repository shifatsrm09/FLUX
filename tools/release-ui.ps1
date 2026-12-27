param([switch]$Beta)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$current = (Get-Content -LiteralPath "$root\VERSION.txt" -Raw).Trim()
$version = if ($Beta) { $current } else { $env:FLUX_RELEASE_VERSION }
$kind = if ($Beta) { 'Beta' } else { 'Release' }
$timer = [Diagnostics.Stopwatch]::StartNew()
$live = ![Console]::IsOutputRedirected
$state = [hashtable]::Synchronized(@{ Step = 0; Log = $null })
$steps = @(
    'Checking requirements', 'Configuring', 'Compiling', 'Deploying runtime',
    'Creating installer', 'Creating portable ZIP', 'Complete'
    'Configuring', 'Compiling', 'Deploying runtime', 'Creating assets',
    'Packaging', 'Finalizing', 'Complete'
    'Preparing', 'Packaging AppImage', 'Finalizing', 'Complete'
)

function Show-Step([int]$step) {
    $name = if ($step -lt 7) { 'EXE' } elseif ($step -lt 14) { 'MSIX' } else { 'Linux' }
    $n = if ($step -lt 14) { ($step % 7) * 3 } else { ($step - 14) * 6 }
    $bar = ('#' * $n) + ('-' * (18 - $n))
    $line = '{0,-5} [{1}] {2,-22}  {3}' -f $name,$bar,$steps[$step],$timer.Elapsed.ToString('hh\:mm\:ss')
    if ($live) {
        [Console]::Write("`r$line")
        if ($n -eq 18) { [Console]::WriteLine() }
    } else {
        Write-Host $line
    }
}

Write-Host ""
Write-Host "FLUX  |  Desktop $kind" -ForegroundColor Cyan
Write-Host "Current version   $current"
Write-Host "Building version  $version"
Write-Host ""

# Keep the console responsive even when the compiler or ZIP writer is silent.
$worker = [PowerShell]::Create()
try {
    $null = $worker.AddCommand("$PSScriptRoot\release.ps1").AddParameter('ProgressState', $state)
    if ($Beta) { $null = $worker.AddParameter('Beta') }
    $job = $worker.BeginInvoke()
    $last = -1
    do {
        $step = $state.Step
        if ($step -ge 7 -and $last -lt 7) { Show-Step 6 }
        if ($step -ge 14 -and $last -lt 14) { Show-Step 13 }
        if ($live -or $last -ne $step) { Show-Step $step }
        $last = $step
    } until ($job.AsyncWaitHandle.WaitOne(500))
    $null = $worker.EndInvoke($job)
    if (!$state.Published) { throw 'Release folder was not created.' }
    if ($last -lt 7) { Show-Step 6 }
    if ($last -lt 14) { Show-Step 13 }
    Show-Step 17
    Write-Host "`nElapsed time  $($timer.Elapsed.ToString('hh\:mm\:ss'))"
    Write-Host "All $kind binaries created at $($state.Published)"
    Write-Host "SUCCESS" -ForegroundColor Green
} catch {
    Write-Host "`n$kind failed: $($_.Exception.GetBaseException().Message)" -ForegroundColor Red
    if ($state.Log) { Write-Host "Build log: $($state.Log)" }
    exit 1
} finally {
    $worker.Dispose()
}
