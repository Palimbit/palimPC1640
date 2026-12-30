# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
project_open pc1640
create_timing_netlist
read_sdc
set fd [open timing-summary.txt w]
set passed 1
set trial_eligible 1
set idx 0
foreach_in_collection op [get_available_operating_conditions] {
 set_operating_conditions $op
 update_timing_netlist
 puts $fd "CORNER $idx $op"
 foreach type {setup hold recovery removal} {
  set paths [get_timing_paths -$type -npaths 1]
  foreach_in_collection path $paths {
   set slack [get_path_info -slack $path]
   puts $fd "$type $slack"
   if {$slack<0} {set passed 0}
  }
  report_timing -$type -npaths 10 -detail full_path -file corner-$idx-$type.rpt
  foreach_in_collection path [get_timing_paths -$type -less_than_slack 0 -npaths 100000] {
   set from [get_node_info -name [get_path_info -from $path]]
   set to [get_node_info -name [get_path_info -to $path]]
   puts $fd "NEGATIVE $type [get_path_info -slack $path] $from -> $to"
   if {$type ne "setup" || ![string match {*|tx_bit} $from] || $to ne "SPI_DO"} {set trial_eligible 0}
  }
 }
 if {[info exists pc1640_payload_net_limit]} {
  # Independent direct-net checks remain active even when a first
  # asynchronous sampling stage has a false path. Fail closed on no paths.
  report_net_delay -file corner-$idx-payload-nets.rpt
  set nf [open corner-$idx-payload-nets.rpt r];set net_text [read $nf];close $nf
  set analyses 0;set bits 0
  foreach line [split $net_text "\n"] {
   if {[regexp {^; (set_net_delay| --) *; *(-?[0-9.]+) *; *([0-9.]+) *; *([0-9.]+) *;} $line all kind slack required actual]} {
    if {$kind eq "set_net_delay"} {incr analyses} else {incr bits}
    if {$slack<0 || $required!=$pc1640_payload_net_limit || $actual>$pc1640_payload_net_limit} {set passed 0;set trial_eligible 0}
   }
  }
  puts $fd "PAYLOAD_NETS analyses=$analyses/$pc1640_payload_net_analyses bits=$bits/$pc1640_payload_net_bits limit=$pc1640_payload_net_limit"
  if {$analyses!=$pc1640_payload_net_analyses || $bits!=$pc1640_payload_net_bits || $bits==0} {set passed 0;set trial_eligible 0}
 }
 report_max_skew -npaths 10 -detail full_path -file corner-$idx-max-skew.rpt
 set sf [open corner-$idx-max-skew.rpt r]
 set skew [read $sf]
 close $sf
 if {![regexp {Worst case slack is (-?[0-9.]+)} $skew all slack] || $slack<0} {set passed 0;set trial_eligible 0}
 incr idx
}
report_clocks -file physical-clocks.rpt
report_clock_transfers -file physical-transfers.rpt
report_ucp -file physical-unconstrained.rpt
set uf [open physical-unconstrained.rpt r]
set ucp [read $uf]
close $uf
foreach line [split $ucp "\n"] {
 if {[regexp {; (Illegal Clocks|Unconstrained [^;]+) *; *([0-9]+) *; *([0-9]+) *;} $line all label setup hold]} {
  if {$setup!=0 || $hold!=0} {set passed 0;set trial_eligible 0}
 }
}
report_exceptions -file physical-exceptions.rpt
report_timing -setup -to [get_ports SPI_DO] -npaths 10 -detail full_path -file SPI-output-setup.rpt
report_timing -hold -to [get_ports SPI_DO] -npaths 10 -detail full_path -file SPI-output-hold.rpt
report_timing -setup -from [get_ports SPI_DI] -npaths 10 -detail full_path -file SPI-input-setup.rpt
report_timing -setup -from [get_ports {SDRAM_DQ[*]}] -npaths 10 -detail full_path -file SDRAM-input-setup.rpt
report_timing -hold -from [get_ports {SDRAM_DQ[*]}] -npaths 10 -detail full_path -file SDRAM-input-hold.rpt
report_timing -setup -to [get_ports {SDRAM_DQ[*] SDRAM_A[*]}] -npaths 10 -detail full_path -file SDRAM-output-setup.rpt
close $fd
set expected_clocks 7
if {[info exists pc1640_output_converter] && $pc1640_output_converter} {set expected_clocks 11}
if {[info exists pc1640_memory96] && $pc1640_memory96} {incr expected_clocks 2}
if {$idx!=3 || [get_collection_size [get_clocks *]]!=$expected_clocks} {set passed 0;set trial_eligible 0}
set result [open timing-gate.txt w]
puts $result "TIMING_PASSED $passed"
puts $result "TRIAL_ELIGIBLE $trial_eligible"
puts $result "TIMING_ACCEPTED $trial_eligible"
close $result
delete_timing_netlist
project_close
# Owner31/10/2026 excludes the known external SPI setup requirement from
# acceptance. Reports/raw TIMING_PASSED stay unchanged. Every other setup,
# hold, recovery, removal, skew or unconstrained-path issue remains blocking.
if {!$trial_eligible} {error "Unaccepted board timing violation; do not assemble/release"}
