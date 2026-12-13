# run_all.ps1 -- whole BRAM "Power vs Data" flow (Lab 7 Task 3), batch mode only.
#   powershell -ExecutionPolicy Bypass -File scripts\run_all.ps1
# Steps: 1 RTL sim sanity, 2 synth/impl/bitstream, 3 post-impl funcsim -> SAIF (16 cases),
#        4 SAIF-annotated report_power per case, 5 CSV.
# vivado.bat may return a non-zero exit code on success: success is judged from the logs.
$ErrorActionPreference = 'Continue'
$VIV  = 'E:\Vivado\2023.2\bin'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    & "$PSScriptRoot\run_rtl_sim.ps1" -Cases 1100,0010
    & "$VIV\vivado.bat" -mode batch -nojournal -log build/impl.log -source scripts/impl_bram_power.tcl | Out-Null
    Select-String -Path build/impl.log -Pattern '^ERROR|^SUMMARY' | ForEach-Object { $_.Line }
    Copy-Item build\bram_power_top.bit '..\..\Bitstreams\4_bram_power_top.bit' -Force
    & "$PSScriptRoot\run_funcsim_saif.ps1"
    & "$VIV\vivado.bat" -mode batch -nojournal -log build/power.log -source scripts/power_bram_saif.tcl | Out-Null
    Select-String -Path build/power.log -Pattern '^CASE_BEGIN|Power 33-26|^ERROR|^SUMMARY' | ForEach-Object { $_.Line }
    py -I scripts\parse_power.py
} finally { Pop-Location }
