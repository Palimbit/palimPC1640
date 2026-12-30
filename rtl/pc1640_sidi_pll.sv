// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// SiDi PLL from the 27 MHz board clock: 48 MHz service clock, the forwarded
// SDRAM clock with phase FORWARDED_PS, and with MEMORY96 a 96 MHz memory
// clock and a 96 MHz capture clock shifted by 6 ns.
module pc1640_sidi_pll #(parameter integer FORWARDED_PS=10706,parameter bit MEMORY96=0)(input wire clock_27,output wire service,forwarded,locked,memory_clk,capture_clk);
 /* verilator lint_off UNUSEDSIGNAL */ wire [4:0] clocks; /* verilator lint_on UNUSEDSIGNAL */ // the PLL has five outputs and four are used
 altpll #(.inclk0_input_frequency(37037),.intended_device_family("Cyclone IV E"),
  .operation_mode("NORMAL"),.compensate_clock("CLK0"),.pll_type("AUTO"),
  .clk0_multiply_by(16),.clk0_divide_by(9),.clk0_duty_cycle(50),.clk0_phase_shift("0"),
  .clk1_multiply_by(MEMORY96 ? 32:16),.clk1_divide_by(9),.clk1_duty_cycle(50),.clk1_phase_shift(FORWARDED_PS),
  .clk2_multiply_by(32),.clk2_divide_by(9),.clk2_duty_cycle(50),.clk2_phase_shift("0"),
  .clk3_multiply_by(32),.clk3_divide_by(9),.clk3_duty_cycle(50),.clk3_phase_shift("6000"),
  .port_inclk0("PORT_USED"),.port_inclk1("PORT_UNUSED"),.port_areset("PORT_UNUSED"),
  .port_clk0("PORT_USED"),.port_clk1("PORT_USED"),.port_clk2(MEMORY96 ? "PORT_USED":"PORT_UNUSED"),.port_clk3(MEMORY96 ? "PORT_USED":"PORT_UNUSED"),.port_locked("PORT_USED"),.width_clock(5)) altpll_component(
  .inclk({1'b0,clock_27}),.areset(1'b0),.clkena(6'b111111),.extclkena(4'b1111),
  .fbin(1'b1),.clkswitch(1'b0),.scanclk(1'b0),.scanaclr(1'b0),.scanclkena(1'b0),
  .scanread(1'b0),.scanwrite(1'b0),.scandata(1'b0),.phasecounterselect(4'b0),
  .phaseupdown(1'b0),.phasestep(1'b0),.configupdate(1'b0),.pllena(1'b1),.pfdena(1'b1),.clk(clocks),.locked(locked));
 assign service=clocks[0];assign forwarded=clocks[1];
 assign memory_clk=MEMORY96 ? clocks[2]:clocks[0];assign capture_clk=MEMORY96 ? clocks[3]:clocks[0];
endmodule
