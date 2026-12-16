<#
.SYNOPSIS
    Lightweight GPU telemetry logger using nvidia-smi.
.DESCRIPTION
    Logs GPU temperature, core clock, memory clock, power draw, VRAM usage,
    utilization, P-state, and active clock throttle reasons every N seconds to a CSV file.
    Run this in a separate terminal window before launching a game so you can inspect
    exact readings right before a crash.
#>
[CmdletBinding()]
param(
    [string]$OutputPath = (Join-Path $PSScriptRoot '..\gpu_telemetry.csv'),
    [int]$IntervalSeconds = 2
)

$nvsmi = "$env:SystemRoot\System32\nvidia-smi.exe"
if (-not (Test-Path $nvsmi)) { $nvsmi = 'nvidia-smi.exe' }

$resolvedPath = [System.IO.Path]::GetFullPath($OutputPath)
$header = 'timestamp,temp_c,gpu_clock_mhz,mem_clock_mhz,power_w,vram_used_mb,gpu_util_pct,pstate,throttle_reasons'

if (-not (Test-Path $resolvedPath)) {
    Set-Content -Path $resolvedPath -Value $header -Encoding UTF8
} else {
    Add-Content -Path $resolvedPath -Value ("# --- NEW SESSION {0} ---" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
}

Write-Host "Logging NVIDIA GPU telemetry every ${IntervalSeconds}s to: $resolvedPath" -ForegroundColor Cyan
Write-Host 'Keep this window open while gaming. Press Ctrl+C to stop.' -ForegroundColor Yellow

while ($true) {
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $raw = & $nvsmi --query-gpu=temperature.gpu,clocks.current.graphics,clocks.current.memory,power.draw,memory.used,utilization.gpu,pstate,clocks_event_reasons.active --format=csv,noheader,nounits 2>&1
    if ($LASTEXITCODE -eq 0 -and $raw) {
        $line = "$ts,$(($raw | Select-Object -First 1).Trim())"
        Add-Content -Path $resolvedPath -Value $line
        Write-Host $line
    } else {
        $line = "$ts,NVIDIA_SMI_ERROR,$($raw -join ' ')"
        Add-Content -Path $resolvedPath -Value $line
        Write-Host $line -ForegroundColor Red
    }
    Start-Sleep -Seconds $IntervalSeconds
}
