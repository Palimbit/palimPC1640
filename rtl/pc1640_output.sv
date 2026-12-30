// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Video output of the board: IGA raster -> SDRAM frames -> VGA or TV (SCART).
// No emulated IGA register, status, interrupt or pixel clock is changed here.
// Every presented pixel lasts the same number of video clocks: one in VGA,
// TV_DIVIDE in TV. The TV pixel rate is 13.5 MHz, so video_clk must be
// exactly 13.5 MHz times TV_DIVIDE while TV is selected.
module pc1640_output #(parameter integer TV_DIVIDE=1)(
 input wire clk,cold_reset,source_reset,pixel_ce,window,
 input wire [9:0] native_x,input wire [8:0] native_y,input wire [11:0] native_width,native_height,
 input wire [5:0] native_red,native_green,native_blue,
 input wire native_irgb200,native_mono,
 input wire video_clk,video_reset,vga,tv_pal,tv_safe,
 input wire osd_write,osd_enabled,input wire [10:0] osd_address,input wire [7:0] osd_data,
 output wire cap_valid,cap_urgent,input wire cap_ready,output wire [22:0] cap_address,
 output wire [3:0] cap_words,output wire [31:0] cap_data,output wire [3:0] cap_mask,input wire cap_take,cap_done,
 output wire out_valid,input wire out_ready,output wire [22:0] out_address,output wire [3:0] out_words,
 input wire out_data_valid,out_done,input wire [31:0] out_data,
 output wire [5:0] red,green,blue,output wire hs,vs,cs,
 output reg presentation_ce,presentation_de,presentation_hsync,presentation_field,
 output wire [31:0] published_frames,dropped_frames,missed_lines
);
 localparam integer TV_DIVIDE_BITS=TV_DIVIDE>1 ? $clog2(TV_DIVIDE):1;
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg vga_meta;
 reg vga_local;
 // Physical selection changes with the pixel clock disabled. Qualify it in
 // the local clock and hold it throughout active presentation.
 always @(posedge video_clk)begin vga_meta<=vga;if(video_reset)vga_local<=vga_meta;end
 // TV: one pixel every TV_DIVIDE video clocks, counted from video reset.
 // VGA: one pixel every video clock.
 reg [TV_DIVIDE_BITS-1:0] tv_phase;
 generate if(TV_DIVIDE>1)begin:tv_divider
  always @(posedge video_clk)if(video_reset || tv_phase==TV_DIVIDE_BITS'(TV_DIVIDE-1))tv_phase<=0;else tv_phase<=tv_phase+1'b1;
 end else begin:tv_every_clock
  always @(posedge video_clk)tv_phase<=0;
 end endgenerate
 wire converted_ce=vga_local || tv_phase==0;
 // Decode the monitor's IRGB interpretation before capture and OSD.
 // Green secondary is the common intensity wire. Six-wire EGA colour and
 // the RGB of CGA/MDA modes, already decoded, pass through unchanged. An EGA
 // mode on the monochrome monitor becomes greys.
 /* verilator lint_off UNUSEDSIGNAL */ wire [5:0] display_r,display_g,display_b; /* verilator lint_on UNUSEDSIGNAL */ // frames hold two bits per component
 pc1640_monitor_colour colour(.irgb(native_irgb200),.mono(native_mono),.red_in(native_red),.green_in(native_green),.blue_in(native_blue),
  .red(display_r),.green(display_g),.blue(display_b));
 wire output_pixel_ce=converted_ce;
 wire publish_toggle,publish_ack;wire [1:0] publish_slot;wire [9:0] publish_width,publish_height;
 pc1640_output_capture capture(.clk(clk),.cold_reset(cold_reset),.source_reset(source_reset),.pixel_ce(pixel_ce),.window(window),
  .x(native_x),.y(native_y),.native_width(native_width),.native_height(native_height),.rgb({display_r[5:4],display_g[5:4],display_b[5:4]}),
  .publish_toggle(publish_toggle),.publish_slot(publish_slot),.publish_width(publish_width),.publish_height(publish_height),.publish_ack(publish_ack),
  .cap_valid(cap_valid),.cap_urgent(cap_urgent),.cap_ready(cap_ready),.cap_address(cap_address),.cap_words(cap_words),.cap_data(cap_data),.cap_mask(cap_mask),.cap_take(cap_take),.cap_done(cap_done),
  .published_frames(published_frames),.dropped_frames(dropped_frames));
 wire interlaced,active,field_start,line_start,field,hsync,vsync,csync_n;wire [9:0] x,y,canvas_width,canvas_height;
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg [1:0] tv_meta,tv_sync;
 reg [1:0] tv_local;
 // Menu controls cross two stages and take effect only in vertical blanking.
 // Changing TV rate keeps the same 13.5 MHz clock and never resets the PC.
 always @(posedge video_clk)begin
  tv_meta<={tv_pal,tv_safe};tv_sync<=tv_meta;
  if(video_reset || (converted_ce && field_start))tv_local<=tv_sync;
 end
 pc1640_output_timing timing(.clk(video_clk),.reset(video_reset),.pixel_ce(converted_ce),.vga(vga_local),.interlaced(interlaced),.active(active),
  .tv_pal(tv_local[1]),.tv_safe(tv_local[0]),
  .hsync(hsync),.vsync(vsync),.csync_n(csync_n),.field_start(field_start),.line_start(line_start),.field(field),.x(x),.y(y),.canvas_width(canvas_width),.canvas_height(canvas_height));
 wire [11:0] pixel_address;wire [7:0] pixel_data;wire [5:0] red_delayed,green_delayed,blue_delayed;
 wire line_write;wire [9:0] line_address;wire [31:0] line_data;
 reg [1:0] cold_release;
 always @(posedge video_clk or posedge cold_reset)if(cold_reset)cold_release<=0;else cold_release<={cold_release[0],1'b1};
 pc1640_output_reader reader(.service_clk(clk),.video_cold_reset(!cold_release[1]),.pixel_ce(converted_ce),.suspend(1'b0),.vga(vga_local),.*);
 pc1640_output_line_ram line_ram(.write_clk(clk),.write(line_write),.write_address(line_address),.write_data(line_data),.read_clk(video_clk),.read_enable(converted_ce),.read_address(pixel_address),.read_data(pixel_data));
 pc1640_output_osd overlay(.write_clk(clk),.write_reset(cold_reset),.write(osd_write),.enabled(osd_enabled),.address(osd_address),.data(osd_data),
  .video_clk(video_clk),.video_reset(video_reset),.pixel_ce(output_pixel_ce),
  .active(active),.hs_in(vga_local ? hsync:csync_n),.vs_in(vsync),.cs_in(csync_n),
  .x(x),.y(y),.canvas_width(canvas_width),.canvas_height(canvas_height),
  .r_delayed(red_delayed),.g_delayed(green_delayed),.b_delayed(blue_delayed),.hs(hs),.vs(vs),.cs(cs),.red(red),.green(green),.blue(blue));
 // Match the two pixel enables of the presentation overlay; the receiving
 // framework sees registered CE, RGB, DE, field and sync together.
 reg de_stage,hsync_stage,field_stage;
 always @(posedge video_clk)begin
  if(video_reset)begin
   presentation_ce<=0;presentation_de<=0;presentation_hsync<=1;presentation_field<=0;
   de_stage<=0;hsync_stage<=1;field_stage<=0;
  end else begin
   presentation_ce<=output_pixel_ce;
   if(output_pixel_ce)begin
    de_stage<=active;hsync_stage<=hsync;field_stage<=field;
    presentation_de<=de_stage;presentation_hsync<=hsync_stage;presentation_field<=field_stage;
   end
  end
 end

endmodule
