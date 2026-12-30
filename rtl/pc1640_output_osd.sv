// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// OSD on the output pixel clock, after frame capture and outside the IGA.
// The bitmap layout is that of pc1640_mist_osd; it is written at 48 MHz and
// read and overlaid on the selected pixel clock.
// Coordinates/sync lead the line-RAM RGB by one pixel clock. Output adds one
// matched register stage, so OSD and sync survive an uninitialized guest raster.
module pc1640_output_osd(
 input wire write_clk,write_reset,write,enabled,input wire [10:0] address,input wire [7:0] data,
 input wire video_clk,video_reset,pixel_ce,active,hs_in,vs_in,cs_in,
 input wire [9:0] x,y,canvas_width,canvas_height,
 input wire [5:0] r_delayed,g_delayed,b_delayed,
 output reg hs,vs,cs,output reg [5:0] red,green,blue
);
 (* ramstyle="M9K,no_rw_check" *) reg [7:0] bitmap[0:2047];
 reg enabled_meta,enabled_sync;
 reg [7:0] pixel_byte;reg [2:0] bit_index;reg overlay_on,active_stage,hs_stage,vs_stage,cs_stage;
 wire [9:0] left=(canvas_width>>1)-10'd256,top=(canvas_height>>1)-10'd64;
 /* verilator lint_off UNUSEDSIGNAL */ wire [9:0] rx=x-left,ry=y-top; /* verilator lint_on UNUSEDSIGNAL */ // the menu is drawn at double size: bit 0 is dropped
 wire [10:0] read_address={ry[6:4],rx[8:1]};
 always @(posedge write_clk)if(write && !write_reset)bitmap[address]<=data;
 always @(posedge video_clk)begin
  enabled_meta<=enabled;enabled_sync<=enabled_meta;
  if(pixel_ce)begin
  pixel_byte<=bitmap[read_address];bit_index<=ry[3:1];
  active_stage<=active;hs_stage<=hs_in;vs_stage<=vs_in;cs_stage<=cs_in;
  // The address subtractors give the position; the size guards keep the
  // menu hidden on canvases too small for it (unsigned centred-coordinate
  // wrap).
  overlay_on<=enabled_sync && active && canvas_width[9] && (|canvas_height[9:7]) && !rx[9] && !(|ry[9:7]);
  end
  if(video_reset)begin
   enabled_meta<=0;enabled_sync<=0;overlay_on<=0;active_stage<=0;
   hs_stage<=1;vs_stage<=1;cs_stage<=1;hs<=1;vs<=1;cs<=1;red<=0;green<=0;blue<=0;
  end else if(pixel_ce)begin
   hs<=hs_stage;vs<=vs_stage;cs<=cs_stage;
   red<=!active_stage ? 6'd0:overlay_on ? (pixel_byte[bit_index] ? 6'd63:6'd0):r_delayed;
   green<=!active_stage ? 6'd0:overlay_on ? (pixel_byte[bit_index] ? 6'd63:6'd0):g_delayed;
   blue<=!active_stage ? 6'd0:overlay_on ? (pixel_byte[bit_index] ? 6'd63:6'd24):b_delayed;
  end
 end
endmodule
