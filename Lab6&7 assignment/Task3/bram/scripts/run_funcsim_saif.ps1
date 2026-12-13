# run_funcsim_saif.ps1 -- Step 3: post-implementation functional simulation -> SAIF
# Needs build\bram_power_funcsim.v (from impl_bram_power.tcl).
# Usage:  powershell -ExecutionPolicy Bypass -File scripts\run_funcsim_saif.ps1 [-Only read_lfsr,write_alt] [-NoCompile]
param([string[]]$Only = @(), [switch]$NoCompile)

$ErrorActionPreference = 'Continue'
$VIV  = 'E:\Vivado\2023.2\bin'
$root = Split-Path -Parent $PSScriptRoot
$run  = Join-Path $root 'build\sim_funcsim'
$saif = Join-Path $root 'saif'
New-Item -ItemType Directory -Force $run, $saif | Out-Null

Push-Location $run
try {
    if (-not $NoCompile) {
        Copy-Item (Join-Path $root 'build\bram_power_funcsim.v'), (Join-Path $root 'sim\tb_power.v') . -Force
        Copy-Item 'E:\Vivado\2023.2\data\verilog\src\glbl.v' . -Force
        & "$VIV\xvlog.bat" bram_power_funcsim.v tb_power.v glbl.v | Out-File -Encoding utf8 xvlog.out
        & "$VIV\xelab.bat" -debug typical -L unisims_ver -L unimacro_ver -L secureip -s tb_power_funcsim tb_power glbl | Out-File -Encoding utf8 xelab.out
        if (Select-String -Path xvlog.out, xelab.out -Pattern '^ERROR' -Quiet) { throw 'compile/elab failed, see build\sim_funcsim\*.out' }
    }
    foreach ($line in Get-Content (Join-Path $PSScriptRoot 'cases.txt')) {
        $f = -split $line; if ($f.Count -lt 3) { continue }
        $op, $pat, $sw = $f
        $name = "bram_${op}_${pat}"
        if ($Only.Count -and ($Only -notcontains "${op}_${pat}")) { continue }
        # past reset and (read mode) past the 16384-cycle fill pass (163.84 us), then record 200 us
        @"
run 200us
open_saif $name.saif
log_saif [get_objects -r /tb_power/dut/*]
run 200us
close_saif
puts "TBRESULT $name LED=[get_value -radix hex /tb_power/LED] time=[current_time]"
quit
"@ | Out-File -Encoding ascii "$name.tcl"
        $t0 = Get-Date
        & "$VIV\xsim.bat" tb_power_funcsim -tclbatch "$name.tcl" -testplusarg "SW$sw" -log "$name.log" | Out-Null
        Move-Item -Force "$name.saif" (Join-Path $saif "$name.saif")
        $fail = Select-String -Path "$name.log" -Pattern 'FAIL|^ERROR|Fatal' -Quiet
        $res  = (Select-String -Path "$name.log" -Pattern '^TBRESULT').Line
        "{0,-18} SW={1} {2}  {3}  ({4:n0} s)" -f $name, $sw, ($(if ($fail) {'FAIL'} else {'PASS'})), $res, ((Get-Date) - $t0).TotalSeconds
    }
} finally { Pop-Location }
