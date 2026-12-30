// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Observe the unmodified native service against a command-level SDRAM model.
module pc1640_platform_lab #(parameter bit FONT_CACHE=0,parameter bit OUTPUT_CONVERTER=0,parameter bit MEMORY96=0,parameter bit ROW_BANK_INTERLEAVE=0,
 // Frame converter: 0 stopped, 1 TV, 2 VGA 800x600. LIVE changes between the
 // three every 1,500,000 clocks while the CPU runs and ends in VGA.
 parameter bit LIVE=0,parameter integer PRESENTATION=1,parameter bit SCAN_GUARD=0)(
 output wire prof_accept,prof_response,prof_lookup,prof_hit,prof_command,prof_native,prof_bus_ready,prof_pin_ready,prof_synced_ready,prof_ale,prof_probe,
 input wire clk,memory_clk,cold_reset,spi_sck,spi_mosi,spi_ss2_n,spi_ss3_n,spi_ss4_n,
 input wire video_clock,inject_error,
 output wire hd_rom_ready,native_run,
 output wire [2:0] observed_write_protected,
 output wire output_active,output_field_start,output_field,output_pixel_ce,
 output wire [9:0] output_x,output_y,
 output wire [31:0] output_published,output_dropped,output_missed,
 output wire spi_miso,bios_ready,management_error,cpu_reset,fault,halted,initialized,
 output wire video_ce,hsync_n,vsync_n,csync_n,tv_blank,video_error,
 output wire [5:0] red,green,blue,
 output wire raw_ce,raw_hs,raw_vs,raw_cs,raw_blank,osd_enabled,unsupported,
 output wire [5:0] raw_r,raw_g,raw_b,
 output wire [9:0] hpos,output wire [8:0] vpos,
 input wire [23:0] peek_address,output wire [15:0] peek_data,
 output integer model_refreshes,model_reads,model_writes,model_max_refresh_gap,
 output wire load_accept,load_write,key_accept,key_pressed,mouse_x_step,mouse_x_positive,
 output wire mouse_y_step,mouse_y_positive,
 output wire [6:0] key_code,output wire [5:0] joystick,
 output wire [1:0] mouse_buttons,output wire [31:0] fdc_media_operations,
 output wire arm_read,arm_write,output wire [31:0] arm_lba,output wire [1:0] arm_unit,
 output wire [31:0] hd_dma_bytes,output wire hd_irq,output wire [7:0] parallel_latch
 ,output wire board_config_safe,output wire [15:0] board_applied
 ,output wire signed [15:0] menu_pcm
 ,output wire [223:0] menu_arch_state
 ,output wire [31:0] missed_pixels
 ,output wire live_vga
 ,output wire [11:0] observed_htotal,observed_vtotal,observed_hdisplay,observed_vdisplay
);
 // Passive peek and pre-existing BDA fixture use logical halfword addresses.
 // Apply the same bijection to model indices; no new bytes/state are injected.
 function automatic [23:0] model_address(input [23:0] logical_half);
  model_address=ROW_BANK_INTERLEAVE ? {logical_half[10:9],logical_half[21:11],logical_half[23:22],logical_half[8:0]}:logical_half;
 endfunction
 wire [12:0] sd_address;wire [1:0] sd_bank,sd_dqm;
 wire sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,dq_oe;
 wire [15:0] dq_o,dq_i;wire uart_sout,speaker,fdc_media_present;wire audio_dac;wire signed [15:0] audio_pcm;
 // An error of the bus, for the bench that clears it with a reset.
 always @(inject_error)if(inject_error)force service.machine.machine.cx_error=1'b1;else release service.machine.machine.cx_error;
 assign hd_rom_ready=service.manager.hd_rom_ready;assign native_run=service.run_enable;
 assign observed_write_protected=service.unit_write_protected;
 // The board raises video_reset, changes the raster and lets it go.
 integer live_clock=0,live_step=0;
 wire live_done=live_clock>=28500000;
 wire live_off=LIVE && !live_done && live_step==0;
 wire live_change=LIVE && live_clock!=0 && live_clock<=28502000 && live_clock%1500000<2000;
 reg live_raster=PRESENTATION==2;assign live_vga=live_raster;
 always @(posedge clk)if(LIVE && native_run && !cpu_reset)begin
  if(live_clock<30000000)live_clock<=live_clock+1;
  if(live_clock%1500000==0 && !live_done)live_step<=live_step==3 ? 0:live_step+1;
  if(live_clock%1500000==1000 && live_clock<=28502000)live_raster<=live_done || live_step==2;
 end
 pc1640_sidi_service #(.FONT_CACHE(FONT_CACHE),.OUTPUT_CONVERTER(OUTPUT_CONVERTER),.MEMORY96(MEMORY96),.SCAN_GUARD(SCAN_GUARD)) service(.*,.uart_sin(1'b1),.video_clk(video_clock),.video_reset(cold_reset || live_change || live_off),.vga(live_vga),.physical_tv(),.separate_hsync());
 generate if(OUTPUT_CONVERTER)begin:with_output
 initial if(PRESENTATION==0)force service.with_output.output_stage.capture.source_reset=1'b1;
 always @(live_off)if(LIVE)begin
  if(live_off)force service.with_output.output_stage.capture.source_reset=1'b1;
  else release service.with_output.output_stage.capture.source_reset;
 end
 pc1640_sdram_stream_model #(.CLOCK_MHZ(MEMORY96 ? 96:48)) ram(
  .clk(MEMORY96 ? memory_clk:clk),.reset(cold_reset),.a(sd_address),.ba(sd_bank),.cs_n(sd_cs_n),.ras_n(sd_ras_n),.cas_n(sd_cas_n),.we_n(sd_we_n),.cke(sd_cke),
  .dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i),.refreshes(model_refreshes),.reads(model_reads),.writes(model_writes),.max_refresh_gap(model_max_refresh_gap));
 assign peek_data=ram.memory[model_address({1'b0,peek_address[23:1]})];
 assign output_pixel_ce=service.with_output.output_stage.output_pixel_ce;
 assign output_active=service.with_output.output_stage.active;assign output_field_start=service.with_output.output_stage.field_start;
 assign output_x=service.with_output.output_stage.x;assign output_y=service.with_output.output_stage.y;assign output_field=service.with_output.output_stage.field;
 assign output_published=service.with_output.output_stage.published_frames;assign output_dropped=service.with_output.output_stage.dropped_frames;assign output_missed=service.with_output.output_stage.missed_lines;
 end else begin:without_output
 sdram_command_model #(.CLOCK_MHZ(48)) ram(
  .clk(clk),.reset(cold_reset),.a(sd_address),.ba(sd_bank),
  .cs_n(sd_cs_n),.ras_n(sd_ras_n),.cas_n(sd_cas_n),.we_n(sd_we_n),.cke(sd_cke),
  .dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i),
  .refreshes(model_refreshes),.reads(model_reads),.writes(model_writes),.max_refresh_gap(model_max_refresh_gap));
 assign peek_data=ram.memory[model_address({1'b0,peek_address[23:1]})];
 assign output_pixel_ce=0;assign output_active=0;assign output_field_start=0;assign output_field=0;assign output_x=0;assign output_y=0;assign output_published=0;assign output_dropped=0;assign output_missed=0;
 end endgenerate
 assign raw_ce=service.raw_ce;assign raw_hs=service.raw_hs;assign raw_vs=service.raw_vs;
 assign raw_cs=service.raw_cs;assign raw_blank=service.raw_blank;
 assign raw_r=service.raw_r;assign raw_g=service.raw_g;assign raw_b=service.raw_b;
 assign hpos=service.hpos;assign vpos=service.vpos;assign osd_enabled=service.osd_enabled;
 assign unsupported=service.machine.unsupported;
 assign board_config_safe=cpu_reset && service.board_bus_idle && !service.board_dma_busy;
 assign board_applied=service.board_options.applied;
 assign menu_pcm=audio_pcm;
 assign menu_arch_state=service.machine.machine.architectural_state;
 assign missed_pixels=service.machine.machine.missed_pixels;
 assign observed_htotal=service.machine.machine.ht;assign observed_vtotal=service.machine.machine.vt;
 assign observed_hdisplay=service.machine.machine.hd;assign observed_vdisplay=service.machine.machine.vd_lines;
 assign load_accept=service.load_valid && service.load_ready;
 assign load_write=service.load_write;
 assign key_accept=service.keyboard_event_valid && service.keyboard_event_ready;
 assign key_code=service.keyboard_event_code;assign key_pressed=service.keyboard_event_pressed;
 assign joystick=service.keyboard_joystick;assign mouse_buttons=service.keyboard_mouse_buttons;
 assign mouse_x_step=service.mouse_x_step;assign mouse_x_positive=service.mouse_x_positive;
 assign mouse_y_step=service.mouse_y_step;assign mouse_y_positive=service.mouse_y_positive;
 assign fdc_media_operations=service.machine.fdc_media_operations;
 assign arm_read=service.manager.arm_read;assign arm_write=service.manager.arm_write;
 assign arm_lba=service.manager.arm_lba;assign arm_unit=service.manager.arm_unit;
 reg [31:0] hd_count;
 always @(posedge clk)if(cold_reset)hd_count<=0;else if(service.machine.machine.dev_valid && service.machine.machine.dev_ready && service.machine.machine.hd_select)hd_count<=hd_count+1'b1;
 assign hd_dma_bytes=hd_count;assign hd_irq=service.machine.machine.hd_irq;assign parallel_latch=service.machine.machine.parallel_data;
`include "pc1640_cache_profile.svh"
`ifndef SYNTHESIS
 // Memory load of the running machine: the most accesses of each client of
 // the controller (0 CPU, DMA and EMS; 1 video memory; 2 the scan) in any
 // block of 256 and of 1,536 service clocks (5.3 and 32 us) with the CPU
 // running. tools/test_platform.py leaves it in run.log.
 wire [2:0] load_take=service.machine.memory_valid & service.machine.memory_ready;
 integer load_n[0:7],load_line[0:7],load_max[0:7],load_line_max[0:7];reg [10:0] load_clock=0;
 initial for(int i=0;i<8;i=i+1)begin load_n[i]=0;load_line[i]=0;load_max[i]=0;load_line_max[i]=0;end
 function automatic bit load_hit(input integer i);case(i)0,1,2:load_hit=load_take[i];3:load_hit=load_take[0] || load_take[1];default:load_hit=0;endcase endfunction
 always @(posedge clk)begin
  load_clock<=load_clock==1535 ? 11'd0:load_clock+11'd1;
  for(int i=0;i<4;i=i+1)begin
   if(load_clock[7:0]==255)begin if(load_n[i]>load_max[i] && native_run && !cpu_reset)load_max[i]<=load_n[i];load_n[i]<=32'(load_hit(i));end
   else if(load_hit(i))load_n[i]<=load_n[i]+1;
   if(load_clock==1535)begin if(load_line[i]>load_line_max[i] && native_run && !cpu_reset)load_line_max[i]<=load_line[i];load_line[i]<=32'(load_hit(i));end
   else if(load_hit(i))load_line[i]<=load_line[i]+1;
  end
 end
 // The adapter reads each line of the picture while it shows the one before.
 // A line that is still being read when the next should start leaves that next
 // one unread, and it shows black. Worst time to read a line of 80 characters
 // or more, the shortest line, and how many starts found the reader busy.
 integer fetch_clocks=0,fetch_worst=0,line_clocks=0,line_short=999999,late_starts=0,fetch_where=0,fetch_lines[0:11];reg fetch_wide=0;initial for(int i=0;i<12;i=i+1)fetch_lines[i]=0;
 always @(posedge clk)if(native_run && !cpu_reset)begin
  line_clocks<=line_clocks+1;
  if(service.machine.machine.iga.renderer.state!=0)begin
   fetch_clocks<=fetch_clocks+1;fetch_wide<=service.machine.machine.iga.renderer.fetch_count>=80;
  end else begin if(fetch_clocks!=0 && fetch_wide)begin
    if(fetch_clocks>fetch_worst)begin fetch_worst<=fetch_clocks;fetch_where<=32'(service.machine.machine.iga.renderer.target_y);end
    fetch_lines[fetch_clocks/200>11 ? 11:fetch_clocks/200]<=fetch_lines[fetch_clocks/200>11 ? 11:fetch_clocks/200]+1;end
   fetch_clocks<=0;end
  if(service.machine.machine.iga.renderer.line_tick)begin
   if(fetch_wide && line_clocks>100 && line_clocks<line_short)line_short<=line_clocks;
   line_clocks<=1;
   if(service.machine.machine.iga.renderer.state!=0)begin late_starts<=late_starts+1;$display("LATE line %0d after %0d clocks, %0d of %0d characters",service.machine.machine.iga.renderer.target_y,fetch_clocks,service.machine.machine.iga.renderer.fetch_column,service.machine.machine.iga.renderer.fetch_count);end
  end
 end
 // Longest waits, in service clocks: a request of the CPU, of a DMA cycle or
 // of the CPU to video memory until its reply; and a DMA request of the
 // refresh timer, the floppy or the hard disk until its acknowledge. HD holds
 // DRQ3 for the whole block, so its figure is the longest without a cycle.
 integer wait_n[0:5],wait_max[0:5];initial for(int i=0;i<6;i=i+1)begin wait_n[i]=0;wait_max[i]=0;end
 function automatic bit waiting(input integer i);case(i)
  0:waiting=service.machine.memory_valid[0] && !service.machine.machine.dma_granted;
  1:waiting=service.machine.memory_valid[0] && service.machine.machine.dma_granted;
  2:waiting=service.machine.memory_valid[1];
  3:waiting=service.machine.machine.refresh_pending && service.machine.machine.dma_dack_n[0];
  4:waiting=service.machine.machine.fdc_drq2 && service.machine.machine.dma_dack_n[2];
  default:waiting=service.machine.machine.hd_drq && service.machine.machine.dma_dack_n[3];
 endcase endfunction
 always @(posedge clk)if(native_run && !cpu_reset)for(int i=0;i<6;i=i+1)
  if(waiting(i))begin wait_n[i]<=wait_n[i]+1;if(wait_n[i]>=wait_max[i])wait_max[i]<=wait_n[i]+1;end else wait_n[i]<=0;
 final $display("WAIT longest, in service clocks: CPU %0d, DMA cycle %0d, video memory %0d; to acknowledge: refresh %0d, floppy %0d, hard disk %0d; SDRAM refresh gap %0d",
  wait_max[0],wait_max[1],wait_max[2],wait_max[3],wait_max[4],wait_max[5],model_max_refresh_gap);
 // A running hash of the SDRAM pins, the picture and the CPU, every clock.
 reg [63:0] trace=64'hcbf29ce484222325;longint trace_clocks=0;
 always @(posedge clk)begin trace_clocks<=trace_clocks+1;
  trace<=({trace[62:0],trace[63]}^{sd_address,sd_bank,sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_dqm,dq_oe,dq_o,raw_ce,raw_hs,raw_vs,raw_r,raw_g,raw_b,cpu_reset}^{menu_arch_state[63:0]^menu_arch_state[127:64]^menu_arch_state[191:128]})*64'h100000001b3;end
 final $display("TRACE %h over %0d clocks",trace,trace_clocks);
 final $display("SCAN worst line read %0d clocks, shortest line %0d clocks, late starts %0d, missed pixels %0d",fetch_worst,line_short,late_starts,missed_pixels);
 final begin $write("SCAN lines by reading time, steps of 200 clocks:");for(int i=0;i<12;i=i+1)$write(" %0d",fetch_lines[i]);$display("; worst at line %0d",fetch_where);end
 final $display("LOAD most accesses in 5.3 us: CPU %0d, video memory %0d, scan %0d, CPU or video memory %0d; in 32 us: %0d, %0d, %0d, %0d",
  load_max[0],load_max[1],load_max[2],load_max[3],load_line_max[0],load_line_max[1],load_line_max[2],load_line_max[3]);
`endif
`ifndef SYNTHESIS
 // CPU clock edges come from rising service clock edges, after the delay of
 // two clock dividers. A control input that changed on a rising service edge
 // would race them, so the CPU's RESET request and run controls may change
 // only on falling service edges.
 wire [2:0] cpu_controls={service.machine.machine.processor.res_n,service.machine.machine.processor.run,service.machine.machine.processor.prefetch_enable};
 reg [2:0] controls_before;
 reg cold_before=1;
 always @(posedge clk)begin controls_before<=cpu_controls;cold_before<=cold_reset;end // the values up to this edge
 always @(negedge clk)if(!cold_reset && !cold_before)
  assert(cpu_controls==controls_before)else $fatal(1,"CPU control input changed on a rising service clock edge");
`endif
endmodule
