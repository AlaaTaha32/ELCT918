# -----------------------------------------------------------------------------
# gen_init.tcl  --  init-file generator for Task 4.1 ($readmemh format)
#
#   Standalone : tclsh scripts/gen_init.tcl <DATA_W> <DEPTH> <outfile>
#   From Tcl   : source scripts/gen_init.tcl ; gen_init 36 1024 init/x.mem
#
# One hex word per line, DEPTH lines, pseudo-random data from a 32-bit LFSR
# (random contents keep Vivado from simplifying the memory).
# Pure Tcl, so it runs inside Vivado on Windows and Linux without Python.
# -----------------------------------------------------------------------------
proc gen_init {data_w depth outfile} {
    set ndig  [expr {($data_w + 3) / 4}]
    set mask  [expr {(1 << $data_w) - 1}]
    set lfsr  0xACE12468
    file mkdir [file dirname $outfile]
    set fh [open $outfile w]
    fconfigure $fh -buffering full -buffersize 1048576
    for {set i 0} {$i < $depth} {incr i} {
        # two LFSR steps give up to 64 random bits (enough for 36)
        set word 0
        for {set k 0} {$k < 2} {incr k} {
            for {set s 0} {$s < 32} {incr s} {
                set fb [expr {(($lfsr >> 31) ^ ($lfsr >> 21) ^ ($lfsr >> 1) ^ $lfsr) & 1}]
                set lfsr [expr {(($lfsr << 1) | $fb) & 0xFFFFFFFF}]
            }
            set word [expr {($word << 32) | $lfsr}]
        }
        puts $fh [format "%0${ndig}llx" [expr {$word & $mask}]]
    }
    close $fh
    return $outfile
}

# standalone use
if {[info exists argv0] && [file tail $argv0] eq "gen_init.tcl" && [llength $argv] == 3} {
    gen_init {*}$argv
    puts "wrote [lindex $argv 2]"
}
