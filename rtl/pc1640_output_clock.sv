// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// 40 MHz VGA (27*40/27) and 13.5 MHz TV (27/2) pixel clocks from the same
// video PLL, integer multiply and divide (VCO 1080 MHz). One pixel per clock
// in both. The clock control block is disabled before the selection changes.
// The main 48 MHz service / 96 MHz SDRAM PLL is separate.
module pc1640_output_clock(input wire clock_27,service_clk,cold_reset,tv,
 output wire video_clk,video_reset,output wire vga);
 /* verilator lint_off UNUSEDSIGNAL */ wire [4:0] clocks;wire locked; /* verilator lint_on UNUSEDSIGNAL */ // the PLL has five outputs and two are used
 altpll #(.inclk0_input_frequency(37037),.intended_device_family("Cyclone IV E"),
  .operation_mode("NORMAL"),.compensate_clock("CLK0"),.pll_type("AUTO"),
  .clk0_multiply_by(40),.clk0_divide_by(27),.clk0_duty_cycle(50),.clk0_phase_shift("0"),
  .clk1_multiply_by(1),.clk1_divide_by(2),.clk1_duty_cycle(50),.clk1_phase_shift("0"),
  .port_inclk0("PORT_USED"),.port_inclk1("PORT_UNUSED"),.port_areset("PORT_UNUSED"),
  .port_clk0("PORT_USED"),.port_clk1("PORT_USED"),.port_locked("PORT_USED"),.width_clock(5)) pll(
  .inclk({1'b0,clock_27}),.areset(1'b0),.clkena(6'b111111),.extclkena(4'b1111),
  .fbin(1'b1),.clkswitch(1'b0),.scanclk(1'b0),.scanaclr(1'b0),.scanclkena(1'b0),
  .scanread(1'b0),.scanwrite(1'b0),.scandata(1'b0),.phasecounterselect(4'b0),
  .phaseupdown(1'b0),.phasestep(1'b0),.configupdate(1'b0),.pllena(1'b1),.pfdena(1'b1),.clk(clocks),.locked(locked));
 reg selected,gate;reg [1:0] state;reg [4:0] wait_count;
 reg locked_meta,locked_sync;
 wire hold_reset=cold_reset || !locked || state!=3;
 always @(posedge service_clk)begin
  locked_meta<=locked;locked_sync<=locked_meta;
  if(cold_reset || !locked_sync)begin selected<=0;gate<=0;state<=0;wait_count<=31;end
  else case(state)
   0:if(wait_count!=0)wait_count<=wait_count-1'b1;else begin selected<=tv;state<=1;wait_count<=31;end
   1:if(wait_count!=0)wait_count<=wait_count-1'b1;else begin gate<=1;state<=2;wait_count<=31;end
   2:if(wait_count!=0)wait_count<=wait_count-1'b1;else state<=3;
   3:if(tv!=selected)begin gate<=0;state<=0;wait_count<=31;end
  endcase
 end
 altclkctrl #(.clock_type("Global Clock"),.ena_register_mode("falling edge"),.number_of_clocks(2),.intended_device_family("Cyclone IV E")) select_clock(
  .inclk(clocks[1:0]),.clkselect({1'b0,selected}),.ena(gate),.outclk(video_clk));
 reg [1:0] release_pipe;
 always @(posedge video_clk or posedge hold_reset)if(hold_reset)release_pipe<=0;else release_pipe<={release_pipe[0],1'b1};
 assign video_reset=!release_pipe[1];assign vga=!selected;
endmodule
