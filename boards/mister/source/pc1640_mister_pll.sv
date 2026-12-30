// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Cyclone V PLL: 48 MHz service clock, the forwarded SDRAM clock, the DQ
// capture clock and a 96 MHz memory clock. The pll/pll_inst hierarchy is
// the one the framework constraints expect.
module pll(input wire refclk,rst,output wire outclk_0,outclk_1,outclk_2,outclk_3,locked);
 pll_0002 pll_inst(.*);
endmodule
module pll_0002(input wire refclk,rst,output wire outclk_0,outclk_1,outclk_2,outclk_3,locked);
 altera_pll #(.fractional_vco_multiplier("false"),.reference_clock_frequency("50.0 MHz"),
  .operation_mode("direct"),.number_of_clocks(4),.output_clock_frequency0("48.0 MHz"),
  .phase_shift0("0 ps"),.duty_cycle0(50),.output_clock_frequency1("48.0 MHz"),
  .phase_shift1("10677 ps"),.duty_cycle1(50),.output_clock_frequency2("48.0 MHz"),
  .phase_shift2("10417 ps"),.duty_cycle2(50),.output_clock_frequency3("96.0 MHz"),.phase_shift3("0 ps"),.duty_cycle3(50),.pll_type("General"),.pll_subtype("General"))
  altera_pll_i(.refclk(refclk),.rst(rst),.outclk({outclk_3,outclk_2,outclk_1,outclk_0}),.locked(locked),.fbclk(1'b0),.fboutclk());
endmodule
// Video clock (CLK_VIDEO), from 50 MHz with integer N=1, M and C and no
// fractional VCO:
//  54 MHz (M=27, C=25), four times the 13.5 MHz TV pixel rate, for TV and for
//  the native raster that the scaler takes; the PLL starts with it;
//  40 MHz (M=24, C=30), the pixel rate of VESA DMT 800x600 at 60 Hz.
// Only the menu changes the clock: M and C are written to the PLL through the
// framework's reconfiguration block. "locked" is low, which resets the video
// side, from the request until the PLL has locked again.
// The pll|pll_inst|altera_pll_i hierarchy puts it in the framework's clock
// group of the core PLL.
module pc1640_mister_video_clock(input wire refclk,service_clk,cold_reset,vga_request,output wire video_clk,locked,output wire vga);
 wire pll_locked,busy;wire [63:0] to_pll,from_pll;
 wire write,running;wire [5:0] address;wire [31:0] data;
 pc1640_mister_video_pll pll(.refclk(refclk),.rst(1'b0),.outclk_0(video_clk),.locked(pll_locked),.reconfig_to_pll(to_pll),.reconfig_from_pll(from_pll));
 pll_cfg video_cfg(.mgmt_clk(service_clk),.mgmt_reset(cold_reset),.mgmt_waitrequest(busy),.mgmt_read(1'b0),.mgmt_write(write),
  .mgmt_readdata(),.mgmt_address(address),.mgmt_writedata(data),.reconfig_to_pll(to_pll),.reconfig_from_pll(from_pll));
 pc1640_mister_video_rate rate(.clk(service_clk),.reset(cold_reset),.vga_request(vga_request),.pll_locked(pll_locked),
  .busy(busy),.write(write),.address(address),.data(data),.vga(vga),.running(running));
 assign locked=running && pll_locked;
endmodule
module pc1640_mister_video_pll(input wire refclk,rst,output wire outclk_0,locked,input wire [63:0] reconfig_to_pll,output wire [63:0] reconfig_from_pll);
 pc1640_mister_video_pll_0002 pll_inst(.*);
endmodule
module pc1640_mister_video_pll_0002(input wire refclk,rst,output wire outclk_0,locked,input wire [63:0] reconfig_to_pll,output wire [63:0] reconfig_from_pll);
 // A reconfigurable PLL takes its counters as given here; Quartus does not work
 // them out from the frequency. VCO 1350 MHz, not divided (pll_vco_div 1).
 // Charge pump and loop filter as in the framework's own reconfigurable PLL.
 altera_pll #(.fractional_vco_multiplier("false"),.reference_clock_frequency("50.0 MHz"),
  .operation_mode("direct"),.number_of_clocks(1),
  .output_clock_frequency0("54.0 MHz"),.phase_shift0("0 ps"),.duty_cycle0(50),
  .pll_type("Cyclone V"),.pll_subtype("Reconfigurable"),
  .m_cnt_hi_div(14),.m_cnt_lo_div(13),.m_cnt_bypass_en("false"),.m_cnt_odd_div_duty_en("true"),
  .n_cnt_hi_div(256),.n_cnt_lo_div(256),.n_cnt_bypass_en("true"),.n_cnt_odd_div_duty_en("false"),
  .c_cnt_hi_div0(13),.c_cnt_lo_div0(12),.c_cnt_prst0(1),.c_cnt_ph_mux_prst0(0),
  .c_cnt_in_src0("ph_mux_clk"),.c_cnt_bypass_en0("false"),.c_cnt_odd_div_duty_en0("true"),
  .pll_vco_div(1),.pll_cp_current(20),.pll_bwctrl(4000),.pll_output_clk_frequency("1350.0 MHz"),
  .pll_fractional_division("1"),.pll_fractional_cout(32),.pll_dsm_out_sel("1st_order"),
  .mimic_fbclk_type("none"),.pll_fbclk_mux_1("glb"),.pll_fbclk_mux_2("m_cnt"),
  .pll_m_cnt_in_src("ph_mux_clk"),.pll_slf_rst("true")) altera_pll_i(
  .refclk(refclk),.rst(rst),.outclk(outclk_0),
  .locked(locked),.fbclk(1'b0),.fboutclk(),.reconfig_to_pll(reconfig_to_pll),.reconfig_from_pll(reconfig_from_pll));
endmodule
