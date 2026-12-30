# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
# PC1640 core constraints, in addition to the MiSTer framework's sys_top.sdc.
# Service 48 MHz, EFI 24 MHz, CPU 8 MHz. All related-clock paths stay timed.
set service [get_clocks {emu|pll|pll_inst|altera_pll_i|*[0].*|divclk}]
if {[get_collection_size $service]!=1} {error "Service 48 MHz clock not unique"}
create_generated_clock -name pc1640_efi -source [get_pins -compatibility_mode {emu|pll|pll_inst|altera_pll_i|*[0].*|divclk}] -divide_by 2 [get_registers {*|service|machine|machine|efi}]
create_generated_clock -name pc1640_cpu -source [get_registers {*|service|machine|machine|efi}] -edges {1 3 7} [get_registers {*|service|machine|machine|processor|frontend|clock_generator|cpu_clk}]
set forwarded [get_pins -compatibility_mode {emu|pll|pll_inst|altera_pll_i|*[1].*|divclk}]
if {[get_collection_size $forwarded]!=1} {error "Forwarded SDRAM clock missing"}
create_generated_clock -name pc1640_sdram_pin -source $forwarded -divide_by 1 [get_ports SDRAM_CLK]
# CL2, -75 SDRAM timing plus a PCB allowance. The sparse chip 0 map works on
# 32, 64 and 128 MiB modules; it does not use their full capacity.
set_input_delay -clock pc1640_sdram_pin -max 6.6 [get_ports {SDRAM_DQ[*]}]
set_input_delay -clock pc1640_sdram_pin -min 1.8 [get_ports {SDRAM_DQ[*]}]
set_output_delay -clock pc1640_sdram_pin -max 2.0 [get_ports {SDRAM_A[*] SDRAM_BA[*] SDRAM_nCS SDRAM_nRAS SDRAM_nCAS SDRAM_nWE SDRAM_CKE SDRAM_DQML SDRAM_DQMH SDRAM_DQ[*]}]
set_output_delay -clock pc1640_sdram_pin -min -1.3 [get_ports {SDRAM_A[*] SDRAM_BA[*] SDRAM_nCS SDRAM_nRAS SDRAM_nCAS SDRAM_nWE SDRAM_CKE SDRAM_DQML SDRAM_DQMH SDRAM_DQ[*]}]
# Only first metastability stages of asynchronous framework/user controls.
foreach name {{*|reset_sync[0]} {*|focus_sync[0]} {{*|service|machine|machine|uart|pin_meta[0]} {*|service|machine|machine|uart|peripheral|pin_meta[0]}}} {
 set regs [get_registers $name]
 if {[get_collection_size $regs]!=1} {error "Native synchronizer missing: $name"}
 set_false_path -to $regs
}
set lock [get_pins -compatibility_mode {emu|pll|pll_inst|altera_pll_i|general[0].gpll~FRACTIONAL_PLL|lock}]
set release [get_registers {*|release_pipe[*]}]
if {[get_collection_size $lock]!=1 || [get_collection_size $release]!=3} {error "Native PLL/reset release endpoints missing"}
set_false_path -from $lock -to $release
# Include the EFI/CPU clocks just created, after the framework's base pass.
derive_clock_uncertainty

# Video clock (CLK_VIDEO), from a second PLL. It is analysed at 54 MHz; for VGA
# 800x600 the menu slows it to 40 MHz, with the video side in reset. It must be in the
# framework's group of core PLL clocks, which is exclusive with the HDMI and
# other clocks. Its crossings with the 48 MHz service clock follow.
set video [get_clocks {emu|video_clock|pll|pll_inst|altera_pll_i|*[0].*|divclk}]
if {[get_collection_size $video]!=1} {error "Video clock missing"}
# Core PLL clocks: service, forwarded and capture of the main PLL (its
# 96 MHz output is unused with SDRAM at 48 MHz), and the video clock.
if {[get_collection_size [get_clocks {*|pll|pll_inst|altera_pll_i|*[*].*|divclk}]]!=4} {error "Video clock outside the core PLL clock group"}
set video_lock [get_pins -compatibility_mode {emu|video_clock|pll|pll_inst|altera_pll_i|cyclonev_pll|fpll_0|fpll|lock}]
if {[get_collection_size $video_lock]!=1} {error "Video PLL lock missing"}
# The lock resets the video-side synchronizers and the queue reader.
set_false_path -from $video_lock
set video_run [get_registers {emu|video_clock|rate|running}]
if {[get_collection_size $video_run]!=1} {error "Video clock release missing"}
set_false_path -from $video_run -to $video
set rate_lock [get_registers {emu|video_clock|rate|locked_meta}]
if {[get_collection_size $rate_lock]!=1} {error "Video lock synchronizer missing"}
set_false_path -to $rate_lock
# Selection of the converter's raster and of the startup picture: first stages
# only.
foreach name {tv_meta status_meta vga_meta} {
 set regs [get_registers "emu|$name"]
 if {[get_collection_size $regs]!=1} {error "Video selection synchronizer missing: $name"}
 set_false_path -to $regs
}
# Native raster queue: Gray ownership flight and skew bounds; an entry is
# written one service clock before its pointer moves, and read two video
# clocks after the pointer arrives.
foreach {source destination bound} {wr_gray wr_meta 18.0 rd_gray rd_meta 20.0} {
 set src [get_registers "emu|native_cross|$source\[*\]"]
 set dst [get_registers "emu|native_cross|$destination\[*\]"]
 if {[get_collection_size $src]<4 || [get_collection_size $dst]<4} {error "Queue Gray endpoints missing"}
 set_max_delay $bound -from $src -to $dst
 set_min_delay 0.0 -from $src -to $dst
 set_max_skew 8.0 -from $src -to $dst
}
# Synthesis normally makes the entries a dual-clock RAM, which needs no
# bound; if they stay registers, their path to the outputs is bounded.
set entries [get_registers -nowarn {emu|native_cross|entries*}]
if {[get_collection_size $entries]>0} {
 set readers [get_registers {emu|native_cross|hs emu|native_cross|vs emu|native_cross|de emu|native_cross|red[*] emu|native_cross|green[*] emu|native_cross|blue[*]}]
 set_max_delay 18.0 -from $entries -to $readers
 set_min_delay 0.0 -from $entries -to $readers
}
# Frame converter between capture (service) and presentation (video): only
# the first synchronizer stages are cut; held payloads get a net bound.
# The menu overlay of the converter is not used here.
foreach pattern {*display|vga_meta *display|reader|publish_rx|toggle_meta *display|capture|ack_meta *display|reader|done_meta *display|reader|job_rx|toggle_meta} {
 set regs [get_registers $pattern]
 if {[get_collection_size $regs]!=1} {error "Missing output synchronizer $pattern"}
 set_false_path -to $regs
}
set tv_control_meta [get_registers {*display|tv_meta*}]
if {[get_collection_size $tv_control_meta]!=2} {error "Missing first-stage TV controls"}
set_false_path -to $tv_control_meta
foreach {source destination} {
 {*display|capture|publish_slot* *display|capture|publish_width* *display|capture|publish_height*} {*display|reader|publish_rx|word_meta*}
 {*display|reader|req_slot* *display|reader|req_y* *display|reader|req_width* *display|reader|req_buffer*} {*display|reader|job_rx|word_meta*}
} {
 set src [get_registers $source];set dst [get_registers $destination]
 if {[get_collection_size $src]==0 || [get_collection_size $dst]==0} {error "Missing presentation bundle $source -> $destination"}
 set_false_path -to $dst
 set_net_delay -max 8.0 -from $src -to $dst
}
set local_release [get_registers {*display|cold_release*}]
if {[get_collection_size $local_release]!=2} {error "Missing local video cold-release"}
set_false_path -from $release -to $local_release
# The framework (outside emu, and the video_calc counters in hps_io) moves
# quasi-static settings and video measurements between clk_sys and CLK_VIDEO
# through its own synchronisers. CLK_VIDEO here is a second PLL with no integer
# relation to clk_sys, so cut only those framework crossings; every crossing
# inside the core stays bounded by the constraints above.
set framework [remove_from_collection [get_keepers *] [get_keepers {emu|*}]]
set video_calc [get_keepers {emu|hps_io|video_calc|*}]
set video_pin [get_pins -compatibility_mode {emu|video_clock|pll|pll_inst|altera_pll_i|*[0].*|divclk}]
if {[get_collection_size $video_pin]!=1} {error "Video clock pin missing"}
set video_keepers [get_fanouts $video_pin]
set video_framework [remove_from_collection $video_keepers [remove_from_collection [get_keepers {emu|*}] $video_calc]]
if {[get_collection_size $video_framework]<100} {error "Framework video registers missing"}
set_false_path -from $service -to $video_framework
set_false_path -from $video_framework -to $service
set_false_path -from $video -to [remove_from_collection $framework $video_keepers]

# Sound Blaster DSP microcontroller (pc1640_mister_sound_blaster, MiSTer only).
# sb_card_mcu advances JT8051, its internal RAM, the MOVX read register and
# the program memory read only on its 12 MHz enable, which at 48 MHz is
# every fourth clock.
# The bus side, the mailboxes and the image load stay single-cycle.
set sb_dsp {*|pc1640_mister_sound_blaster:blaster|sb_card_mcu:dsp|}
set sb_mcu [get_registers -nowarn [list "${sb_dsp}jt8051:cpu|*" "${sb_dsp}sb_mcu_iram:memory|storage*" "${sb_dsp}sb_mcu_iram:memory|q*" "${sb_dsp}xread_q*"]]
set sb_rom [get_registers -nowarn {*|pc1640_mister_sound_blaster:blaster|sb_firmware_store:firmware|altsyncram:*}]
if {[get_collection_size $sb_mcu]==0 || [get_collection_size $sb_rom]==0} {error "Sound Blaster DSP registers missing"}
set_multicycle_path -setup -from $sb_mcu -to $sb_mcu 4
set_multicycle_path -hold -from $sb_mcu -to $sb_mcu 3
set_multicycle_path -setup -from $sb_mcu -to $sb_rom 4
set_multicycle_path -hold -from $sb_mcu -to $sb_rom 3
set_multicycle_path -setup -from $sb_rom -to $sb_mcu 4
set_multicycle_path -hold -from $sb_rom -to $sb_mcu 3
