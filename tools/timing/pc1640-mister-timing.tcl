# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
project_open PC1640
create_timing_netlist
# Explicit order avoids Quartus exporting flattened QIP assignments in a
# different order from the fitter. These are the project's two SDC inputs.
read_sdc pc1640-complete.sdc
set fd [open timing-summary.txt w]
set passed 1
set index 0
foreach_in_collection op [get_available_operating_conditions] {
 set_operating_conditions $op
 update_timing_netlist
 puts $fd "CORNER $index $op"
 foreach type {setup hold recovery removal} {
  set paths [get_timing_paths -$type -npaths 1]
  foreach_in_collection path $paths {
   set slack [get_path_info -slack $path]
   puts $fd "$type $slack"
   if {$slack<0} {set passed 0}
  }
  report_timing -$type -npaths 10 -detail full_path -file corner-$index-$type.rpt
 }
 incr index
}
report_clocks -file clocks.rpt
report_clock_transfers -file clock-transfers.rpt
report_ucp -file unconstrained.rpt
report_exceptions -file exceptions.rpt
report_timing -setup -from [get_ports {SDRAM_DQ[*]}] -npaths 10 -detail full_path -file sdram-input-setup.rpt
report_timing -hold -from [get_ports {SDRAM_DQ[*]}] -npaths 10 -detail full_path -file sdram-input-hold.rpt
report_timing -setup -to [get_ports {SDRAM_DQ[*] SDRAM_A[*]}] -npaths 10 -detail full_path -file sdram-output-setup.rpt
report_timing -hold -to [get_ports {SDRAM_DQ[*] SDRAM_A[*]}] -npaths 10 -detail full_path -file sdram-output-hold.rpt
if {$index<3} {set passed 0}
foreach name {pc1640_efi pc1640_cpu pc1640_sdram_pin} {
 if {[get_collection_size [get_clocks $name]]!=1} {set passed 0}
}
set service [get_clocks {emu|pll|pll_inst|altera_pll_i|*[0].*|divclk}]
foreach direction {out in} {
 if {$direction=="out"} {set from [get_clocks pc1640_cpu];set to $service} else {set from $service;set to [get_clocks pc1640_cpu]}
 set paths [get_timing_paths -setup -from_clock $from -to_clock $to -npaths 1]
 if {[get_collection_size $paths]==0} {set passed 0}
 report_timing -setup -from_clock $from -to_clock $to -npaths 5 -detail full_path -file native-cpu-$direction.rpt
}
close $fd
set fd [open timing-gate.txt w]
puts $fd "TIMING_PASSED $passed"
close $fd
delete_timing_netlist
project_close
if {!$passed} {error "Timing failed: do not assemble or deliver RBF"}
