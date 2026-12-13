# run_rtl_sim.ps1 -- Step 1: behavioural xsim sanity check of bram_power_top
# Usage (from anywhere):  powershell -ExecutionPolicy Bypass -File scripts\run_rtl_sim.ps1 [-Cases 1100,0010,...]
param([string[]]$Cases = @('1100','0010','1010','0101','1111','0000'))

$ErrorActionPreference = 'Continue'
$VIV  = 'E:\Vivado\2023.2\bin'
$root = Split-Path -Parent $PSScriptRoot
$run  = Join-Path $root 'build\sim_rtl'
New-Item -ItemType Directory -Force $run | Out-Null
Copy-Item (Join-Path $root 'rtl\bram.v'), (Join-Path $root 'rtl\bram_power_top.v'), (Join-Path $root 'sim\tb_power.v') $run -Force
Push-Location $run
try {
    & "$VIV\xvlog.bat" -d BEHAV bram.v bram_power_top.v tb_power.v | Out-File -Encoding utf8 xvlog.out
    & "$VIV\xelab.bat" -debug typical -s tb_power_rtl tb_power | Out-File -Encoding utf8 xelab.out
    "run all`nquit" | Out-File -Encoding ascii run_rtl.tcl
    foreach ($c in $Cases) {
        & "$VIV\xsim.bat" tb_power_rtl -tclbatch run_rtl.tcl -testplusarg "SW$c" -log "xsim_rtl_$c.log" | Out-Null
        Select-String -Path "xsim_rtl_$c.log" -Pattern 'tb_power:|addr_r=|BAD|FAIL|SCOREBOARD|ERROR' | ForEach-Object { $_.Line }
        ''
    }
} finally { Pop-Location }
