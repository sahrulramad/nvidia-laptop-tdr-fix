<#
.SYNOPSIS
    Removes the NvidiaLaptop_StableClockCap Scheduled Task and restores factory stock clocks.
.DESCRIPTION
    Unregisters the task, deletes C:\ProgramData\NvidiaLaptopTdrFix,
    and runs nvidia-smi -rgc / -rmc. Requires Administrator privileges.
#>
[CmdletBinding()]
param(
    [int]$GpuIndex = 0
)

$ErrorActionPreference = 'Continue'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error 'Administrator privileges are required. Please re-run PowerShell as Administrator.'
    exit 1
}

$taskName = 'NvidiaLaptop_StableClockCap'
if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    Write-Host "Removed Scheduled Task: $taskName" -ForegroundColor Cyan
} else {
    Write-Host "Scheduled Task '$taskName' was not found." -ForegroundColor Yellow
}

$installDir = 'C:\ProgramData\NvidiaLaptopTdrFix'
if (Test-Path $installDir) {
    Remove-Item -Path $installDir -Recurse -Force
    Write-Host "Removed directory: $installDir" -ForegroundColor Cyan
}

$nvsmi = "$env:SystemRoot\System32\nvidia-smi.exe"
if (-not (Test-Path $nvsmi)) { $nvsmi = 'nvidia-smi.exe' }

& $nvsmi -i $GpuIndex -rgc
& $nvsmi -i $GpuIndex -rmc
Write-Host 'Done! NVIDIA GPU clocks restored to factory stock defaults.' -ForegroundColor Green
