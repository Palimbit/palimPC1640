// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Output raster, independent of the IGA raster, interrupt and status.
// VGA: DMT 800x600 at 60 Hz, 40 MHz. TV (SCART): 625/50 or 525/59.94 at
// 13.5 MHz. Low pictures use 312/262 progressive lines (50.08/60.05 Hz).
// RGB, no chroma encoder. BT.470-5 tables 1-1/1-2 define the pulses;
// EBU Tech 3267 defines PAL sampling.
// Safe framing rescales the whole source inside black margins; no IGA changes.
// Equalizing/serration pulses belong to CSYNC, not an AND of HSYNC/VSYNC.
module pc1640_output_timing(
 input wire clk,reset,pixel_ce,vga,interlaced,tv_pal,tv_safe,
 output wire active,hsync,vsync,csync_n,field_start,line_start,field,
 output wire [9:0] x,y,canvas_width,canvas_height
);
 // The clock selector enables only one raster at a time, so VGA and TV
 // share one pair of counters.
 reg [10:0] h_count;reg [9:0] v_count;
 wire [10:0] h_vga=h_count;wire [9:0] v_vga=v_count;
 wire [8:0] half_pixel=h_count[8:0];wire [9:0] half_line=v_count;
 reg half_phase,tv_field,last_interlaced,last_pal;
 wire [8:0] half_last=tv_pal ? 9'd431:9'd428;
 wire [9:0] half_width=tv_pal ? 10'd432:10'd429;
 wire [10:0] last_pixel=vga ? 11'd1055:{2'b0,half_last};
 wire [9:0] last_line=vga ? 10'd627:
  (tv_pal ? (interlaced ? 10'd624:10'd623):(interlaced ? 10'd524:10'd523));
 wire [9:0] tv_h={1'b0,half_pixel}+(half_phase ? half_width:10'd0);
 // PAL starts the pre-equalizing sequence on the other H/2 phase so that
 // broad-sync onset and displayed even/odd rows have the proper relationship.
 wire [9:0] full_start=tv_pal ? (interlaced && !tv_field ? 10'd47:10'd48):
  (interlaced && tv_field ? 10'd43:10'd42);
 wire [9:0] inset=tv_safe ? (tv_pal ? 10'd32:10'd24):10'd0;
 wire [9:0] active_half_start=full_start+inset;
 wire [9:0] active_halves=tv_pal ? (tv_safe ? 10'd512:10'd576):(tv_safe ? 10'd432:10'd480);
 wire [9:0] left_edge=(tv_pal ? 10'd132:10'd122)+(tv_safe ? 10'd40:10'd0);
 wire [9:0] tv_width=tv_safe ? 10'd640:10'd720;
 /* verilator lint_off UNUSEDSIGNAL */ wire [9:0] active_half=half_line-active_half_start; /* verilator lint_on UNUSEDSIGNAL */ // counted in half lines: bit 0 is dropped
 // Decode the finite presentation choices rather than adding variable bounds
 // at runtime. Identical intervals, including the one-half-line field shift.
 wire [9:0] active_half_end=tv_pal ?
  (tv_safe ? (interlaced && !tv_field ? 10'd591:10'd592):(interlaced && !tv_field ? 10'd623:10'd624)):
  (tv_safe ? (interlaced && tv_field ? 10'd499:10'd498):(interlaced && tv_field ? 10'd523:10'd522));
 wire [9:0] right_edge=tv_pal ? (tv_safe ? 10'd812:10'd852):(tv_safe ? 10'd802:10'd842);
 wire tv_vactive=half_line>=active_half_start && half_line<active_half_end;
 wire [8:0] tv_line=active_half[9:1];
 wire tv_hsync=tv_h<(tv_pal ? 10'd64:10'd63);
 wire tv_vsync=half_line>=(tv_pal ? 10'd5:10'd6) && half_line<(tv_pal ? 10'd10:10'd12);
 wire tv_sync=half_line<(tv_pal ? 10'd5:10'd6) ? half_pixel<32:
  tv_vsync ? half_pixel<(tv_pal ? 9'd368:9'd366):
  half_line<(tv_pal ? 10'd15:10'd18) ? half_pixel<32:tv_hsync;
 assign active=vga ? h_vga<800 && v_vga<600:tv_h>=left_edge && tv_h<right_edge && tv_vactive;
 assign x=vga ? h_vga[9:0]:tv_h-left_edge;
 assign y=vga ? v_vga:interlaced ? {tv_line,tv_field}: {1'b0,tv_line};
 assign canvas_width=vga ? 10'd800:tv_width;
 assign canvas_height=vga ? 10'd600:interlaced ? active_halves:{1'b0,active_halves[9:1]};
 // DMT sync polarity is positive; TV separate sync and composite are negative.
 assign hsync=vga ? h_vga>=840 && h_vga<968:!tv_hsync;
 assign vsync=vga ? v_vga>=601 && v_vga<605:!tv_vsync;
 assign csync_n=vga ? !(hsync || vsync):!tv_sync;
 assign line_start=vga ? h_vga==0:tv_h==0;
 assign field_start=vga ? h_vga==0 && v_vga==600:half_pixel==0 && half_line==0;
 assign field=!vga && interlaced && tv_field;
 always @(posedge clk)begin
  last_interlaced<=interlaced;last_pal<=tv_pal;
  if(reset || (!vga && (last_interlaced!=interlaced || last_pal!=tv_pal)))begin
   h_count<=0;v_count<=vga ? 10'd600:10'd0;half_phase<=tv_pal && interlaced;tv_field<=0;
  end
  else if(pixel_ce)begin
   if(h_count==last_pixel)begin
    h_count<=0;
    if(!vga)half_phase<=!half_phase;
    if(v_count==last_line)begin
     v_count<=0;if(!vga)tv_field<=interlaced ? !tv_field:1'b0;
    end else v_count<=v_count+1'b1;
   end else h_count<=h_count+1'b1;
  end
 end
endmodule
