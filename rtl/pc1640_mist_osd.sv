// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// ARM supplies the 256x64 monochrome bitmap, in eight vertical-byte lines.
// The overlay is outside the IGA. All video signals receive the same delay.
module pc1640_mist_osd(
 input wire clk,reset,enabled,write,input wire [10:0] address,input wire [7:0] data,
 input wire [9:0] hpos,input wire [8:0] vpos,input wire active,
 input wire ce_in,hs_in,vs_in,cs_in,blank_in,
 input wire [5:0] r_in,g_in,b_in,
 output reg ce,hs,vs,cs,blank,output reg [5:0] red,green,blue
);
 reg [7:0] bitmap[0:2047];reg [7:0] pixel_byte;
 wire [9:0] x=hpos-10'd64;wire [8:0] y=vpos-9'd36;
 wire [10:0] read_address={y[6:4],x[8:1]};
 reg [2:0] bit_index;reg overlay;
 always @(posedge clk)begin
  if(write && !reset)bitmap[address]<=data;
  pixel_byte<=bitmap[read_address];bit_index<=y[3:1];
  // The beam runs while the guest's display-enable/active flag is low.
  // Coordinates arrive one service cycle before the matching ce_in/RGB.
  overlay<=enabled && hpos>=64 && hpos<576 && vpos>=36 && vpos<164;
  if(reset)begin ce<=0;hs<=1;vs<=1;cs<=1;blank<=1;red<=0;green<=0;blue<=0;overlay<=0;end
  else begin
   ce<=ce_in;hs<=hs_in;vs<=vs_in;cs<=cs_in;blank<=blank_in;
   if(ce_in)begin
    red<=overlay ? (pixel_byte[bit_index] ? 6'h3f:6'h00):r_in;
    green<=overlay ? (pixel_byte[bit_index] ? 6'h3f:6'h00):g_in;
    blue<=overlay ? (pixel_byte[bit_index] ? 6'h3f:6'h18):b_in;
   end
  end
 end
endmodule
