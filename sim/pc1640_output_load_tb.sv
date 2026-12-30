// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// Load of the SDRAM with the frame converter off (MODE 0), giving TV (1) or
// VGA 800x600 (2), with the controller, the converter and a command-level
// memory model. The CPU and the DMA controller share one bus, and an 8 MHz 8086
// bus cycle takes at least 500 ns (CYCLE service clocks). Each cycle is one
// of two things: a word of memory and its parity (client 0, two accesses) or
// one access to video memory (client 1). VIDEO is how many cycles of each 16
// are to video memory. No program can ask for more than a cycle every 500 ns
// without a pause; a shorter CYCLE shows the margin. OVERLOAD does both things
// in every cycle, which the bus cannot. Client 2 is the scan:
// 80 characters of each line of a 640x350 picture, one read at a time and the
// next SCAN_GAP clocks after the reply, as the adapter does. It has to end
// within a line, 744 dots at 16.257 MHz: 2,197 clocks, the shortest line of
// 80 characters in the tables of the ROM. The limit of the CPU in figures: 64
// bus cycles in 32 us, 128 accesses. The machine in tools/test_platform.py
// --concurrent does 40 and has to leave a tenth of the line free. Here, at the
// limit, a line has to be read in 2,050 clocks.
module pc1640_output_load_tb #(parameter integer MODE=0,SCAN_GAP=6,SCAN_PACE=22,CYCLE=24,VIDEO=4,parameter bit MEMORY96=0,OVERLOAD=0,SCAN_GUARD=!MEMORY96);
 reg clk=0,memory_clk=0,video_clk=0;
 initial forever begin memory_clk=1;clk=1;#5.208;memory_clk=0;#5.208;memory_clk=1;clk=0;#5.208;memory_clk=0;#5.208;end
 initial forever begin #(MODE==2 ? 12.5:9.259);video_clk=!video_clk;end
 reg cold_reset=1,video_reset=1;wire initialized;
 reg [25:0] dots=0;reg pixel_ce=0;reg [9:0] nx=0;reg [8:0] ny=0;wire window=nx<640 && ny<350;
 always @(posedge clk)begin pixel_ce<=dots+26'd16257000>=26'd48000000;dots<=dots+26'd16257000>=26'd48000000 ? dots+26'd16257000-26'd48000000:dots+26'd16257000;if(pixel_ce)begin if(nx==743)begin nx<=0;ny<=ny==363 ? 9'd0:ny+9'd1;end else nx<=nx+10'd1;end end
 reg [2:0] req_valid=0;wire [2:0] req_ready,rsp_valid;reg [22:0] a0=0,a1=0,a2=0;reg w0=0;wire [95:0] rsp_rdata;
 wire cap_valid,cap_urgent,cap_ready,cap_take,cap_done;wire [22:0] cap_address,out_address;wire [3:0] cap_words,cap_mask,out_words;wire [31:0] cap_data,out_data;
 wire out_valid,out_ready,out_data_valid,out_done;wire [31:0] published,dropped,missed;
 wire [12:0] sd_address;wire [1:0] sd_bank,sd_dqm;wire sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,dq_oe;wire [15:0] dq_o,dq_i;
 pc1640_output #(.TV_DIVIDE(4)) display(.clk(clk),.cold_reset(cold_reset),.source_reset(MODE==0 || !initialized),.pixel_ce(pixel_ce),.window(window),
  .native_x(nx),.native_y(ny),.native_width(12'd640),.native_height(12'd350),.native_red(nx[5:0]),.native_green(ny[5:0]),.native_blue(6'd63),
  .native_irgb200(1'b0),.native_mono(1'b0),.video_clk(video_clk),.video_reset(video_reset),.vga(MODE==2),.tv_pal(1'b0),.tv_safe(1'b0),
  .osd_write(1'b0),.osd_enabled(1'b0),.osd_address(11'b0),.osd_data(8'b0),.*,.red(),.green(),.blue(),.hs(),.vs(),.cs(),
  .presentation_ce(),.presentation_de(),.presentation_hsync(),.presentation_field(),
  .published_frames(published),.dropped_frames(dropped),.missed_lines(missed));
 pc1640_sdram_output_bus #(.MEMORY96(MEMORY96),.SCAN_GUARD(SCAN_GUARD),.SCAN_PACE(SCAN_PACE)) bus(.clk(clk),.memory_clk(memory_clk),.cold_reset(cold_reset),
  .req_valid(req_valid),.req_ready(req_ready),.req_write({2'b01,w0}),.req_address({a2,a1,a0}),.req_wdata(96'b0),.req_byte_enable(12'hfff),
  .rsp_valid(rsp_valid),.rsp_ready(3'b111),.rsp_rdata(rsp_rdata),.*);
 pc1640_sdram_stream_model #(.CLOCK_MHZ(MEMORY96 ? 96:48)) ram(.clk(MEMORY96 ? memory_clk:clk),.reset(cold_reset),.a(sd_address),.ba(sd_bank),
  .cs_n(sd_cs_n),.ras_n(sd_ras_n),.cas_n(sd_cas_n),.we_n(sd_we_n),.cke(sd_cke),.dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i),
  .refreshes(),.reads(),.writes(),.max_refresh_gap());
 integer age[0:2],worst[0:2],served[0:2],total[0:2];integer cpu_due=0,late=0,line_clocks=0,line_worst=0,gap=0,queue=0;reg [1:0] cpu=0;reg vram=0;reg measuring=0;
 initial for(int i=0;i<3;i=i+1)begin age[i]=0;worst[i]=0;served[i]=0;total[i]=0;end
 always @(posedge clk)if(initialized)begin
  if(pixel_ce && nx==0 && ny<350)begin
   if(queue!=0 || age[2]!=0)late=late+1;
   queue=80;line_clocks=0;
  end else line_clocks=line_clocks+1;
  cpu_due=cpu_due>=CYCLE-1 ? 0:cpu_due+1;
  if(cpu_due==0)begin if(OVERLOAD || $urandom%16<VIDEO)vram=1;if(OVERLOAD || !vram)cpu=2;end
  for(int i=0;i<3;i=i+1)begin
   if(req_valid[i] && req_ready[i])req_valid[i]<=0;
   if(rsp_valid[i])begin
    if(measuring)begin served[i]<=served[i]+1;total[i]<=total[i]+age[i];if(age[i]>worst[i])worst[i]<=age[i];end
    age[i]<=0;
   end else if(age[i]!=0)age[i]<=age[i]+1;
  end
  if(age[0]==0 && !req_valid[0] && cpu!=0)begin cpu=cpu-2'd1; req_valid[0]<=1;age[0]<=1;w0<=1'($urandom);a0<=$urandom%4==0 ? 23'h100000+23'($urandom%524288):23'($urandom%163840);end
  if(age[1]==0 && !req_valid[1] && vram)begin vram=0; req_valid[1]<=1;age[1]<=1;a1<=23'h080000+23'($urandom%65536);end
  if(gap!=0)gap=gap-1;
  if(rsp_valid[2])begin gap=SCAN_GAP;if(queue==0 && measuring && line_clocks>line_worst)line_worst=line_clocks;end
  if(age[2]==0 && !req_valid[2] && queue!=0 && gap==0)begin req_valid[2]<=1;age[2]<=1;a2<=a2==23'h08ffff ? 23'h080000:a2<23'h080000 ? 23'h080000:a2+1'b1;queue=queue-1;end
 end
 initial begin
  repeat(8)@(negedge clk);cold_reset=0;repeat(8)@(posedge video_clk);video_reset=0;wait(initialized);
  #60000000;measuring=1;#100000000;measuring=0;
  $display("mode %0d cycle %0d ns video %0d/16 overload %0d memory %0d MHz: client 0 %0d served, mean %0d ns, worst %0d ns; client 1 %0d served, worst %0d ns; scan %0d served, worst %0d ns, longest line %0d of 2197 clocks, %0d late; frames %0d published %0d dropped, %0d missed lines",
   MODE,CYCLE*1000/48,VIDEO,OVERLOAD,MEMORY96 ? 96:48,served[0],total[0]*21/served[0],worst[0]*21,served[1],worst[1]*21,served[2],worst[2]*21,line_worst,late,published,dropped,missed);
  if(MODE!=0 && published<4)$fatal(1,"the converter published %0d frames",published);
  if(MODE!=0 && dropped!=0)$fatal(1,"dropped frames");
  if(missed!=0)$fatal(1,"missed lines");
  if(late!=0 || line_worst>2050)$fatal(1,"the scan has no margin");
  $display("PASS");$finish;
 end
endmodule
