<#
.SYNOPSIS
    Resets NVIDIA GPU core and memory clock locks back to factory stock defaults.
.DESCRIPTION
    Runs nvidia-smi -rgc and -rmc. Requires Administrator privileges.
#>
[CmdletBinding()]
param(
    [int]$GpuIndex = 0
)

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error 'Administrator privileges are required. Please re-run PowerShell as Administrator.'
    exit 1
}

$nvsmi = "$env:SystemRoot\System32\nvidia-smi.exe"
if (-not (Test-Path $nvsmi)) { $nvsmi = 'nvidia-smi.exe' }

Write-Host ("Resetting GPU {0} core & memory clocks to stock defaults..." -f $GpuIndex) -ForegroundColor Cyan
& $nvsmi -i $GpuIndex -rgc
& $nvsmi -i $GpuIndex -rmc
Write-Host 'Done! Factory stock boost behavior restored.' -ForegroundColor Green
