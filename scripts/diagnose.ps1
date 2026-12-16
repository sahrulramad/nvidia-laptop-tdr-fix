<#
.SYNOPSIS
    Read-only diagnostic script for NVIDIA Laptop GPU TDR / DXGI_ERROR_DEVICE_HUNG crashes.
.DESCRIPTION
    Inspects nvidia-smi telemetry, Event Viewer (nvlddmkm / Display / BugCheck),
    Windows graphics registry settings (TDR, HAGS, MPO), Pagefile, and BIOS version.
    Makes NO changes to your system.
#>
[CmdletBinding()]
param(
    [int]$Days = 30
)

$ErrorActionPreference = 'SilentlyContinue'

Write-Host '=== SYSTEM & BIOS ===' -ForegroundColor Cyan
$cs   = Get-CimInstance Win32_ComputerSystem
$os   = Get-CimInstance Win32_OperatingSystem
$bios = Get-CimInstance Win32_BIOS
Write-Output ("Model : {0} {1}" -f $cs.Manufacturer, $cs.Model)
Write-Output ("OS    : {0} (Build {1})" -f $os.Caption, $os.BuildNumber)
Write-Output ("BIOS  : {0} ({1})" -f $bios.SMBIOSBIOSVersion, $bios.ReleaseDate)
Write-Output ("RAM   : {0:N1} GB usable" -f ($cs.TotalPhysicalMemory / 1GB))

Write-Host "`n=== NVIDIA GPU TELEMETRY (nvidia-smi) ===" -ForegroundColor Cyan
$nvsmi = "$env:SystemRoot\System32\nvidia-smi.exe"
if (-not (Test-Path $nvsmi)) { $nvsmi = 'nvidia-smi.exe' }

$gpuCsv = & $nvsmi --query-gpu=name,driver_version,vbios_version,pstate,temperature.gpu,clocks.current.graphics,clocks.max.graphics,clocks.current.memory,clocks.max.memory,power.draw,power.default_limit,memory.total --format=csv,noheader,nounits 2>&1
if ($LASTEXITCODE -eq 0 -and $gpuCsv) {
    $fields = ($gpuCsv | Select-Object -First 1) -split ',\s*'
    Write-Output ("GPU          : {0}" -f $fields[0])
    Write-Output ("Driver       : {0} (VBIOS: {1})" -f $fields[1], $fields[2])
    Write-Output ("State / Temp : {0} | {1} C | Power: {2} W / {3} W" -f $fields[3], $fields[4], $fields[9], $fields[10])
    Write-Output ("Core Clock   : current {0} MHz | max {1} MHz" -f $fields[5], $fields[6])
    Write-Output ("Memory Clock : current {0} MHz | max {1} MHz" -f $fields[7], $fields[8])
    Write-Output ("VRAM         : {0} MiB" -f $fields[11])

    $maxCore = 0; $maxMem = 0
    [void][int]::TryParse($fields[6], [ref]$maxCore)
    [void][int]::TryParse($fields[8], [ref]$maxMem)
    if ($maxCore -gt 1000 -and $maxMem -gt 1000) {
        $suggestedCore = [Math]::Max(1200, [int]([Math]::Floor(($maxCore * 0.75) / 50) * 50))
        $suggestedMem  = [Math]::Max(2000, [int]([Math]::Floor(($maxMem - 400) / 100) * 100))
        Write-Host ("Suggested conservative test cap: -MaxCoreMHz {0} -MaxMemMHz {1}" -f $suggestedCore, $suggestedMem) -ForegroundColor Yellow
    }
} else {
    Write-Warning 'nvidia-smi failed or no NVIDIA GPU was detected.'
}

Write-Host "`n=== GRAPHICS REGISTRY & PAGEFILE ===" -ForegroundColor Cyan
$gd  = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
$dwm = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'
Write-Output ("HwSchMode (HAGS)      : {0}  (1=Off, 2=On)" -f $gd.HwSchMode)
Write-Output ("TdrDelay / TdrDdiDelay: {0} / {1}  (blank = default 2s / 5s)" -f $gd.TdrDelay, $gd.TdrDdiDelay)
Write-Output ("OverlayTestMode (MPO) : {0}  (5 = MPO disabled, blank = enabled)" -f $dwm.OverlayTestMode)
Get-CimInstance Win32_PageFileUsage | ForEach-Object {
    Write-Output ("Pagefile              : {0} (Allocated: {1} MB, Peak: {2} MB)" -f $_.Name, $_.AllocatedBaseSize, $_.PeakUsage)
}

Write-Host ("`n=== GPU CRASH EVENTS (Last {0} Days) ===" -f $Days) -ForegroundColor Cyan
$since = (Get-Date).AddDays(-$Days)
$nvEvents = Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='nvlddmkm'; StartTime=$since}
$disp4101 = Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Display'; Id=4101; StartTime=$since}
$bugChecks = Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WER-SystemErrorReporting'; StartTime=$since}

Write-Output ("nvlddmkm errors      : {0}" -f $nvEvents.Count)
Write-Output ("Display 4101 resets  : {0}" -f $disp4101.Count)
Write-Output ("System BugChecks     : {0}" -f $bugChecks.Count)

if ($nvEvents.Count -gt 0) {
    Write-Output "`nTop nvlddmkm patterns:"
    $nvEvents | Group-Object {
        $p1 = if ($_.Properties.Count -ge 2) { [string]$_.Properties[1].Value } else { '' }
        $p1 = $p1 -replace 'ESR 0x[0-9a-fA-F=x ]+', 'ESR <hex>' `
                  -replace 'GPC \d+, TPC \d+, SM \d+', 'GPC/TPC/SM' `
                  -replace '^[0-9a-fA-F ]{20,}$', '<hex-dump>'
        "ID=$($_.Id): $p1"
    } | Sort-Object Count -Descending | Select-Object -First 10 Count, Name | Format-Table -AutoSize
}

$wdDumps = Get-ChildItem 'C:\Windows\LiveKernelReports\WATCHDOG' -Filter '*.dmp'
Write-Output ("Total WATCHDOG dumps : {0}" -f $wdDumps.Count)
