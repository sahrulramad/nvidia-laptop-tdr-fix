<#
.SYNOPSIS
    Temporarily caps NVIDIA GPU core and memory clocks for stability testing.
.DESCRIPTION
    Applies clock ceilings using official nvidia-smi (-lgc / -lmc).
    Changes automatically reset on reboot, or immediately via reset-clocks.ps1.
    Requires Administrator privileges.
.EXAMPLE
    .\apply-temp-cap.ps1 -MaxCoreMHz 1550 -MaxMemMHz 5600
#>
[CmdletBinding()]
param(
    [int]$MinCoreMHz = 210,
    [int]$MaxCoreMHz = 1550,
    [int]$MinMemMHz  = 405,
    [int]$MaxMemMHz  = 5600,
    [int]$GpuIndex   = 0,
    [switch]$SkipMemLock
)

$ErrorActionPreference = 'Stop'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error 'Administrator privileges are required to lock GPU clocks. Please re-run PowerShell as Administrator.'
    exit 1
}

if ($MaxCoreMHz -le $MinCoreMHz) { throw "MaxCoreMHz ($MaxCoreMHz) must be greater than MinCoreMHz ($MinCoreMHz)." }
if (-not $SkipMemLock -and $MaxMemMHz -le $MinMemMHz) { throw "MaxMemMHz ($MaxMemMHz) must be greater than MinMemMHz ($MinMemMHz)." }

$nvsmi = "$env:SystemRoot\System32\nvidia-smi.exe"
if (-not (Test-Path $nvsmi)) { $nvsmi = 'nvidia-smi.exe' }

Write-Host ("Applying Core Clock cap on GPU {0}: {1}-{2} MHz..." -f $GpuIndex, $MinCoreMHz, $MaxCoreMHz) -ForegroundColor Cyan
& $nvsmi -i $GpuIndex -lgc "$MinCoreMHz,$MaxCoreMHz"
if ($LASTEXITCODE -ne 0) { throw "nvidia-smi -lgc failed with exit code $LASTEXITCODE" }

if (-not $SkipMemLock) {
    Write-Host ("Applying Memory Clock cap on GPU {0}: {1}-{2} MHz..." -f $GpuIndex, $MinMemMHz, $MaxMemMHz) -ForegroundColor Cyan
    & $nvsmi -i $GpuIndex -lmc "$MinMemMHz,$MaxMemMHz"
    if ($LASTEXITCODE -ne 0) {
        Write-Warning 'Memory clock locking (-lmc) is not supported on this GPU/driver. Core clock cap is still active.'
    }
}

Write-Host "`nCurrent GPU status:" -ForegroundColor Green
& $nvsmi -i $GpuIndex --query-gpu=name,pstate,temperature.gpu,clocks.current.graphics,clocks.current.memory,power.draw --format=csv
Write-Host "`nDone! Test your games now. Reboot or run .\reset-clocks.ps1 to revert." -ForegroundColor Yellow
