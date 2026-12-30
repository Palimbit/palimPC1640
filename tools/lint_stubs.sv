// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Port declarations of the Intel primitives the core instantiates, so that
// tools/check_lint.py can elaborate the synthesis configuration. They have no
// behaviour and are never compiled into a bitstream or a simulation.
// verilator lint_off DECLFILENAME
// verilator lint_off UNUSEDSIGNAL
// verilator lint_off UNUSEDPARAM
// verilator lint_off UNDRIVEN
module altpll #(parameter bandwidth_type="",clk0_divide_by=1,clk0_duty_cycle=50,clk0_multiply_by=1,
 clk0_phase_shift="",clk1_divide_by=1,clk1_duty_cycle=50,clk1_multiply_by=1,clk1_phase_shift="",
 clk2_divide_by=1,clk2_duty_cycle=50,clk2_multiply_by=1,clk2_phase_shift="",
 clk3_divide_by=1,clk3_duty_cycle=50,clk3_multiply_by=1,clk3_phase_shift="",
 clk4_divide_by=1,clk4_duty_cycle=50,clk4_multiply_by=1,clk4_phase_shift="",compensate_clock="",
 inclk0_input_frequency=0,intended_device_family="",lpm_hint="",lpm_type="",operation_mode="",
 pll_type="",port_activeclock="",port_areset="",port_clkbad0="",port_clkbad1="",port_clkloss="",
 port_clkswitch="",port_configupdate="",port_fbin="",port_inclk0="",port_inclk1="",port_locked="",
 port_pfdena="",port_phasecounterselect="",port_phasedone="",port_phasestep="",port_phaseupdown="",
 port_pllena="",port_scanaclr="",port_scanclk="",port_scanclkena="",port_scandata="",
 port_scandataout="",port_scandone="",port_scanread="",port_scanwrite="",port_clk0="",port_clk1="",
 port_clk2="",port_clk3="",port_clk4="",port_clk5="",port_clkena0="",port_clkena1="",port_clkena2="",
 port_clkena3="",port_clkena4="",port_clkena5="",port_extclk0="",port_extclk1="",port_extclk2="",
 port_extclk3="",self_reset_on_loss_lock="",width_clock=5)(
 input [1:0] inclk,input areset,pfdena,pllena,fbin,clkswitch,configupdate,
 input [5:0] clkena,input [3:0] extclkena,phasecounterselect,
 input phasestep,phaseupdown,scanaclr,scanclk,scanclkena,scandata,scanread,scanwrite,
 output [4:0] clk,output [3:0] extclk,output [1:0] clkbad,
 output activeclock,clkloss,enable0,enable1,fbmimicbidir,fbout,fref,icdrclk,locked,phasedone,
 output scandataout,scandone,sclkout0,sclkout1,vcooverrange,vcounderrange);
endmodule
module altsyncram #(parameter operation_mode="",intended_device_family="",ram_block_type="",
 width_a=1,widthad_a=1,numwords_a=1,width_b=1,widthad_b=1,numwords_b=1,width_byteena_a=1,
 width_byteena_b=1,byte_size=8,address_reg_b="",outdata_reg_a="",outdata_reg_b="",
 read_during_write_mode_port_a="",read_during_write_mode_port_b="",
 read_during_write_mode_mixed_ports="",power_up_uninitialized="",init_file="",lpm_type="",
 clock_enable_input_a="",clock_enable_input_b="",clock_enable_output_a="",clock_enable_output_b="")(
 input clock0,clock1,clocken0,clocken1,aclr0,aclr1,wren_a,wren_b,rden_a,rden_b,addressstall_a,addressstall_b,
 input [widthad_a-1:0] address_a,input [widthad_b-1:0] address_b,
 input [width_a-1:0] data_a,input [width_b-1:0] data_b,
 input [width_byteena_a-1:0] byteena_a,input [width_byteena_b-1:0] byteena_b,
 output [width_a-1:0] q_a,output [width_b-1:0] q_b);
endmodule
module altclkctrl #(parameter clock_type="",intended_device_family="",ena_register_mode="",number_of_clocks=4,
 width_clkselect=2)(
 input [number_of_clocks-1:0] inclk,input [width_clkselect-1:0] clkselect,input ena,output outclk);
endmodule
module altera_pll #(parameter fractional_vco_multiplier="",reference_clock_frequency="",
 operation_mode="",number_of_clocks=1,output_clock_frequency0="",phase_shift0="",duty_cycle0=50,
 output_clock_frequency1="",phase_shift1="",duty_cycle1=50,output_clock_frequency2="",
 phase_shift2="",duty_cycle2=50,output_clock_frequency3="",phase_shift3="",duty_cycle3=50,
 pll_type="",pll_subtype="",
 m_cnt_hi_div=1,m_cnt_lo_div=1,m_cnt_bypass_en="",m_cnt_odd_div_duty_en="",
 n_cnt_hi_div=1,n_cnt_lo_div=1,n_cnt_bypass_en="",n_cnt_odd_div_duty_en="",
 c_cnt_hi_div0=1,c_cnt_lo_div0=1,c_cnt_prst0=1,c_cnt_ph_mux_prst0=0,c_cnt_in_src0="",
 c_cnt_bypass_en0="",c_cnt_odd_div_duty_en0="",pll_vco_div=1,pll_cp_current=0,pll_bwctrl=0,
 pll_output_clk_frequency="",pll_fractional_division="",pll_fractional_cout=32,pll_dsm_out_sel="",
 mimic_fbclk_type="",pll_fbclk_mux_1="",pll_fbclk_mux_2="",pll_m_cnt_in_src="",pll_slf_rst="")(
 input refclk,rst,fbclk,input [63:0] reconfig_to_pll,output [63:0] reconfig_from_pll,
 output [number_of_clocks-1:0] outclk,output locked,fboutclk);
endmodule
// PLL reconfiguration block of the MiSTer framework (sys/pll_cfg/pll_cfg.v).
module pll_cfg(input mgmt_clk,mgmt_reset,output mgmt_waitrequest,input mgmt_read,mgmt_write,output [31:0] mgmt_readdata,
 input [5:0] mgmt_address,input [31:0] mgmt_writedata,output [63:0] reconfig_to_pll,input [63:0] reconfig_from_pll);
endmodule
// The MiSTer host interface (sys/hps_io.sv), reduced to the ports the core connects.
module hps_io #(parameter CONF_STR="",VDNUM=1,WIDE=0)(
 input clk_sys,inout [45:0] HPS_BUS,inout [35:0] EXT_BUS,
 output wire [64:0] RTC,
 output [127:0] status,output [1:0] buttons,output [10:0] ps2_key,output [24:0] ps2_mouse,
 output [31:0] joystick_0,joystick_1,
 output ioctl_download,ioctl_wr,input ioctl_wait,output [15:0] ioctl_index,output [26:0] ioctl_addr,
 output [(WIDE ? 15:7):0] ioctl_dout,
 output [VDNUM-1:0] img_mounted,output img_readonly,output [63:0] img_size,
 input [VDNUM-1:0] sd_rd,sd_wr,output [VDNUM-1:0] sd_ack,
 input [31:0] sd_lba[VDNUM],input [5:0] sd_blk_cnt[VDNUM],
 output [(WIDE ? 12:13):0] sd_buff_addr,output [(WIDE ? 15:7):0] sd_buff_dout,output sd_buff_wr,
 input [(WIDE ? 15:7):0] sd_buff_din[VDNUM],
 input [127:0] status_in,input status_set,input [15:0] status_menumask,input info_req,input [7:0] info,
 input ioctl_upload_req,input [7:0] ioctl_upload_index,input [(WIDE ? 15:7):0] ioctl_din,
 input new_vmode,video_rotated,output forced_scandoubler);
endmodule
