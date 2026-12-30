# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
# SiDi board constraints: clocks, SDRAM, ARM SPI and UART interfaces, and
# the clock-domain crossings of the core.
create_clock -name osc27 -period 37.037037 [get_ports CLOCK_27]
create_clock -name spi -period 41.666667 [get_ports SPI_SCK]
derive_pll_clocks
set pc1640_memory96 0
set memory_clock [get_clocks {*|altpll_component|auto_generated|pll1|clk[2]}]
set capture_clock [get_clocks {*|altpll_component|auto_generated|pll1|clk[3]}]
if {[get_collection_size $memory_clock]==1 && [get_collection_size $capture_clock]==1} {set pc1640_memory96 1}
set service [get_clocks {*|altpll_component|auto_generated|pll1|clk[0]}]
if {[get_collection_size $service] != 1} {error "Service PLL clock not unique"}
create_generated_clock -name efi -source [get_pins {pll|altpll_component|auto_generated|pll1|clk[0]}] -divide_by 2 [get_registers {system|machine|machine|efi}]
create_generated_clock -name cpu -source [get_registers {system|machine|machine|efi}] -edges {1 3 7} [get_registers {system|machine|machine|processor|frontend|clock_generator|cpu_clk}]
derive_clock_uncertainty
set forward_pin [get_pins {pll|altpll_component|auto_generated|pll1|clk[1]}]
if {[get_collection_size $forward_pin] != 1} {error "Forwarded PLL clock not found"}
create_generated_clock -name sdram_pin -source $forward_pin -divide_by 1 [get_ports SDRAM_CLK]
# MT48LC16M16A2-75 at CL2, with a PCB allowance.
set_input_delay -clock sdram_pin -max 6.6 [get_ports {SDRAM_DQ[*]}]
set_input_delay -clock sdram_pin -min 1.8 [get_ports {SDRAM_DQ[*]}]
set_output_delay -clock sdram_pin -max 2.0 [get_ports {SDRAM_A[*] SDRAM_BA[*] SDRAM_nCS SDRAM_nRAS SDRAM_nCAS SDRAM_nWE SDRAM_CKE SDRAM_DQML SDRAM_DQMH SDRAM_DQ[*]}]
set_output_delay -clock sdram_pin -min -1.3 [get_ports {SDRAM_A[*] SDRAM_BA[*] SDRAM_nCS SDRAM_nRAS SDRAM_nCAS SDRAM_nWE SDRAM_CKE SDRAM_DQML SDRAM_DQMH SDRAM_DQ[*]}]
if {[info exists pc1640_output_converter] && $pc1640_output_converter} {
 set service_outputs [get_ports {LED AUDIO_L AUDIO_R}]
} else {set service_outputs [get_ports {VGA_R[*] VGA_G[*] VGA_B[*] VGA_HS VGA_VS LED AUDIO_L AUDIO_R}]}
set_output_delay -clock $service -max 2.0 $service_outputs
set_output_delay -clock $service -min 0.0 $service_outputs
# AT91SAM7S, doc6175 table37-22. 48MHz MCK /2 SPI, CPOL=1,NCPHA=0.
# MOSI falling launch:2ns +0.5ns relative PCB flight allowance.
set_input_delay -clock spi -clock_fall -max 2.5 [get_ports SPI_DI]
set_input_delay -clock spi -clock_fall -min -0.5 [get_ports SPI_DI]
# SAM7S input resynchronization: MISO same-edge constraint, not half-cycle.
# SPI3=26.5+20.833333/2=36.916667ns; add0.6ns round-trip PCB allowance.
set_output_delay -clock spi -clock_fall -max 37.516667 [get_ports SPI_DO]
set_output_delay -clock spi -clock_fall -min 0.0 [get_ports SPI_DO]
# Output-enable is a frame qualifier, not serial data. Firmware guarantees
# 83ns CS-to-first-clock. Require enable within15ns, leaving >=68ns lead.
# TimeQuest subtracts the port's37.516667ns external delay from max_delay.
# 52.516667-37.516667=15ns at the physical output-enable endpoint.
set_max_delay 52.516667 -from [get_ports {SPI_SS2 SPI_SS3 CONF_DATA0}] -to [get_ports SPI_DO]
set_min_delay 0.0 -from [get_ports {SPI_SS2 SPI_SS3 CONF_DATA0}] -to [get_ports SPI_DO]
# CS frame recovery model is stricter than the firmware's4MCK DLYBS (~83ns).
set_input_delay -clock spi -max 2.0 [get_ports {SPI_SS2 SPI_SS3 CONF_DATA0}]
set_input_delay -clock spi -min 0.0 [get_ports {SPI_SS2 SPI_SS3 CONF_DATA0}]
# Serial asynchronous pin: all UART state machines synchronize the input.
set_input_delay -clock $service -max 0.0 [get_ports UART_RXD]
set_input_delay -clock $service -min 0.0 [get_ports UART_RXD]
set_output_delay -clock $service -max 2.0 [get_ports UART_TXD]
set_output_delay -clock $service -min 0.0 [get_ports UART_TXD]
set lock_pin [get_pins {pll|altpll_component|auto_generated|pll1|locked}]
set release_regs [get_registers {release_pipe*}]
if {[get_collection_size $lock_pin] != 1 || [get_collection_size $release_regs] != 3} {error "Reset synchronizer not found"}
set_false_path -from $lock_pin -to $release_regs
# Single-bit CDC qualifiers: false only to first synchronizer stages.
foreach name {read_meta write_meta overflow_meta selected_meta} {
 set regs [get_registers "*|manager|spi|$name"]
 if {[get_collection_size $regs] != 1} {error "SPI synchronizer $name not found"}
 set_false_path -to $regs
}
# Gray buses have explicit flight/skew bounds; do not mask them by clock groups.
foreach {source destination bound} {rd_gray rd_meta 20.0 wr_gray wr_meta 40.0} {
 set src [get_registers "*|manager|spi|$source\[*\]"]
 set dst [get_registers "*|manager|spi|$destination\[*\]"]
 # Gray MSB equals binary MSB. Area synthesis may merge that one register
 # into binary[5]; constrain its real keeper, rather than requiring an alias.
 if {[get_collection_size $src] == 5} {
  for {set bit 0} {$bit<5} {incr bit} {
   set low [get_registers [format {*|manager|spi|%s[%d]} $source $bit]]
   if {[get_collection_size $low] != 1} {error "Gray lower bit missing"}
  }
  set binary [string map {_gray _binary} $source]
  set msb [get_registers [format {*|manager|spi|%s[5]} $binary]]
  if {[get_collection_size $msb] != 1} {error "Merged Gray MSB missing"}
  set src [add_to_collection $src $msb]
 }
 if {[get_collection_size $src] != 6 || [get_collection_size $dst] != 6} {error "Gray CDC endpoints missing"}
 set_max_delay $bound -from $src -to $dst
 set_min_delay 0.0 -from $src -to $dst
 set_max_skew 10.0 -from $src -to $dst
}
# LBA is held until the native ARM completes its single pending request.
set lba_src [get_registers {*|manager|cache_lba[*]}]
set lba_dst [get_registers {*|manager|spi|request_lba[*]}]
if {[get_collection_size $lba_src] != 20 || [get_collection_size $lba_dst] != 20} {error "Expanded LBA bundle not found"}
set_max_delay 40.0 -from $lba_src -to $lba_dst
set_min_delay 0.0 -from $lba_src -to $lba_dst
# Expanded native media also holds the two-bit drive tag with the LBA.
set unit_src [get_registers {*|manager|cache_unit[*]}]
set unit_dst [get_registers {*|manager|spi|request_unit[*]}]
if {[get_collection_size $unit_src] != 2 || [get_collection_size $unit_dst] != 2} {error "Unit bundle not found"}
set_max_delay 40.0 -from $unit_src -to $unit_dst
set_min_delay 0.0 -from $unit_src -to $unit_dst
# Asynchronous cold assertion; SCK release uses its two-stage local reset pipe.
set spi_resets [get_registers {*|manager|spi|sck_reset_pipe[*]}]
if {[get_collection_size $spi_resets] != 2} {error "SPI reset pipe not found"}
set_false_path -from $release_regs -to $spi_resets
# Frame flops are held by CS while cold reset releases; the ARM sees no ID
# until initialized. CS recovery/removal itself remains timed above.
set frame_regs [get_registers {*|manager|spi|bit_count[*] *|manager|spi|shift[*] *|manager|spi|command[*] *|manager|spi|first *|manager|spi|byte_count[*] *|manager|spi|tx_bit}]
set_false_path -from $release_regs -to $frame_regs
# Startup enable only: initialization and reset release precede any valid ID.
if {$pc1640_memory96} {
 set init_reg [get_registers {*|*engine|source_initialized}]
 # Async assertion/local synchronous release only. All held request, stream
 # response and arbitration data paths retain related-clock setup/hold checks.
 set memory_resets [get_registers {*|*engine|memory_reset_pipe[*]}]
 if {[get_collection_size $memory_resets]!=2} {error "Memory reset pipe missing"}
 set_false_path -from $release_regs -to $memory_resets
} else {set init_reg [get_registers {*|*engine|initialized}]}
if {[get_collection_size $init_reg] != 1} {error "SDRAM init endpoint missing"}
set_max_delay 52.516667 -from [add_to_collection $release_regs $init_reg] -to [get_ports SPI_DO]
set_min_delay 0.0 -from [add_to_collection $release_regs $init_reg] -to [get_ports SPI_DO]
# UART RX is asynchronous; only its first metastability stage is excluded.
set uart_meta [get_registers {{*|uart|pin_meta[0]} {*|uart|peripheral|pin_meta[0]}}]
if {[get_collection_size $uart_meta] != 1} {error "UART RX synchronizer missing"}
set_false_path -from [get_ports UART_RXD] -to $uart_meta
