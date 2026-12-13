# run_all_ddr.ps1 -- reproduce the DDR2 half of Task 3 (Windows PowerShell).
#   powershell -ExecutionPolicy Bypass -File scripts\run_all_ddr.ps1 [-SkipBuild]
# Judge success from the logs in build\ (grep ERROR / SUMMARY), not from the exit code.
param([switch]$SkipBuild)
$vivado = 'E:\Vivado\2023.2\bin\vivado.bat'
$root   = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force (Join-Path $root 'build') | Out-Null
Push-Location (Join-Path $root 'build')
try {
    if (-not $SkipBuild) {
        & $vivado -mode batch -source ../scripts/build_ddr.tcl -log build_ddr.log -nojournal | Out-Null
    }
    & $vivado -mode batch -source ../scripts/find_nets_ddr.tcl   -log find_nets.log   -nojournal | Out-Null
    & $vivado -mode batch -source ../scripts/power_ddr_cases.tcl -log power_cases.log -nojournal | Out-Null
    & $vivado -mode batch -source ../scripts/sens_ddr_ctrl.tcl   -log sens_ctrl.log   -nojournal | Out-Null
    py ../scripts/parse_power_ddr.py
    Select-String -Path *.log -Pattern '^ERROR|^SUMMARY' | ForEach-Object { $_.Line }
} finally { Pop-Location }
