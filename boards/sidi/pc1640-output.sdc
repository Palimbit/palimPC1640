# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
# SiDi constraints with the video output converter: the board constraints
# plus the two pixel clocks and their crossings.
set pc1640_output_converter 1
source source/pc1640-board.sdc
set vga_parent [get_pins {*output_clock|pll|auto_generated|pll1|clk[0]}]
set tv_parent [get_pins {*output_clock|pll|auto_generated|pll1|clk[1]}]
set pixel_mux [get_pins {*output_clock|select_clock|auto_generated|clkctrl1|outclk}]
if {[get_collection_size $vga_parent]!=1 || [get_collection_size $tv_parent]!=1 || [get_collection_size $pixel_mux]!=1} {error "Presentation mux/parents not unique"}
create_generated_clock -name pixel_vga -source $vga_parent -divide_by 1 $pixel_mux
create_generated_clock -name pixel_tv -source $tv_parent -divide_by 1 -add $pixel_mux
set vga_clock [get_clocks pixel_vga]
set tv_clock [get_clocks pixel_tv]
set_clock_groups -logically_exclusive -group $vga_clock -group $tv_clock
# Include both mux-output clocks in the clock uncertainty derivation.
derive_clock_uncertainty
# Static output selection is latched throughout operation and changes only
# while video_reset masks/resets the consumers. It is NOT a per-pixel datum.
set output_mode [get_registers {*output_stage|vga_local}]
if {[get_collection_size $output_mode]!=1} {error "Missing latched output mode"}
set_false_path -from $output_mode
# Both pixel clocks carry one pixel per clock (VGA 40 MHz, TV 13.5 MHz). The
# presentation takes its pixels only from the frame converter, never from the
# native raster directly, so no native register reaches either pixel clock.
set pixels [get_ports {VGA_R[*] VGA_G[*] VGA_B[*] VGA_HS VGA_VS}]
foreach clock [list $vga_clock $tv_clock] {
 set_output_delay -clock $clock -max 2.0 -add_delay $pixels
 set_output_delay -clock $clock -min 0.0 -add_delay $pixels
}
# Only first synchronizer stages exclude asynchronous data arrival.
foreach pattern {*|reader|publish_rx|toggle_meta *|capture|ack_meta *|reader|done_meta *|reader|job_rx|toggle_meta *|overlay|enabled_meta *output_stage|vga_meta *output_clock|locked_meta} {
 set regs [get_registers $pattern]
 if {[get_collection_size $regs]!=1} {error "Missing output synchronizer $pattern"}
 set_false_path -to $regs
}
# A held word enters a dedicated first-stage register bank at the receiver.
set tv_control_meta [get_registers {*output_stage|tv_meta*}]
if {[get_collection_size $tv_control_meta]!=2} {error "Missing first-stage TV controls"}
set_false_path -to $tv_control_meta
# Their second synchronizer stage and field-boundary latches remain timed.
# Only that asynchronous sampling edge is excepted. The enabled destination
# registers use its PREVIOUS sample after two toggle stages, and all paths
# from the bank to those registers retain ordinary setup/hold analysis.
# Bound each direct source-Q -> bank-D net to8ns, independent of false-path
# precedence/clock latency. Even the48MHz destination has >12ns settling
# margin before the following sample. No positive flight-time floor is
# required: payload changes wait for the return ACK. No clock groups cut.
set pc1640_payload_net_limit 8.0
set pc1640_payload_net_analyses 0
set pc1640_payload_net_bits 0
foreach {source destination} {
 {*|capture|publish_slot* *|capture|publish_width* *|capture|publish_height*} {*|reader|publish_rx|word_meta*}
 {*|reader|req_slot* *|reader|req_y* *|reader|req_width* *|reader|req_buffer*} {*|reader|job_rx|word_meta*}
} {
 set src [get_registers $source];set dst [get_registers $destination]
 if {[get_collection_size $src]==0 || [get_collection_size $dst]==0} {error "Missing presentation bundle $source -> $destination"}
 set_false_path -to $dst
 set_net_delay -max $pc1640_payload_net_limit -from $src -to $dst
 incr pc1640_payload_net_analyses
 incr pc1640_payload_net_bits [get_collection_size $dst]
}
# Asynchronous assertion / local synchronous cold-release, separately from
# physical mode changes. This does not reset or mask mailbox payload paths.
set local_release [get_registers {*output_stage|cold_release*}]
if {[get_collection_size $local_release]!=2} {error "Missing local video cold-release"}
set_false_path -from $release_regs -to $local_release
set pixel_release [get_registers {*output_clock|release_pipe*}]
set pixel_lock [get_pins {*output_clock|pll|auto_generated|pll1|locked}]
if {[get_collection_size $pixel_release]!=2 || [get_collection_size $pixel_lock]!=1} {error "Missing presentation reset release"}
set_false_path -from $release_regs -to $pixel_release
set_false_path -from $pixel_lock -to $pixel_release
# Mode-control FSM asserts the asynchronous pixel-reset synchronizer while
# gated, and releases it only after32 service clocks with the new clock live.
set mode_state [get_registers {*output_clock|state*}]
set mode_bits [get_collection_size $mode_state]
# Quartus recodes this four-state FSM to one-hot (observed state.00/.01/.10/.11).
if {$mode_bits!=2 && $mode_bits!=4} {error "Missing mode control state"}
set_false_path -from $mode_state -to $pixel_release
# Dedicated CLKCTRL falling-edge enable is the first asynchronous capture.
# The FSM waits32 service clocks after gate-off before select, and32 after
# gate-on before reset release. No other clock-control/data path is excluded.
set gate_reg [get_registers {*output_clock|gate}]
set gate_capture [get_registers {*output_clock|select_clock*ena_reg}]
if {[get_collection_size $gate_reg]!=1 || [get_collection_size $gate_capture]!=1} {error "Missing hard clock-enable capture"}
set_false_path -from $gate_reg -to $gate_capture
