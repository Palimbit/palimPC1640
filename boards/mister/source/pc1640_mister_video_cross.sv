// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Native raster from the 48 MHz service clock to the 54 MHz video clock, for
// the MiSTer scaler only. Each enabled pixel, with its syncs and display
// enable, enters an eight-entry queue; the video side sends it on with one
// enable as soon as it arrives. The video clock is faster than any pixel
// rate written, so the queue never fills. Gray pointers carry ownership.
module pc1640_mister_video_cross(
 input wire write_clk,write_reset,ce_in,hs_in,vs_in,de_in,
 input wire [7:0] r_in,g_in,b_in,
 input wire read_clk,read_reset,
 output reg ce,hs,vs,de,
 output reg [7:0] red,green,blue
);
 reg [26:0] entries[0:7];
 reg [3:0] wr_binary,wr_gray,rd_binary,rd_gray;
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg [3:0] rd_meta,wr_meta;
 reg [3:0] rd_sync,wr_sync;
 wire full=wr_gray=={~rd_sync[3:2],rd_sync[1:0]};
 wire [3:0] wr_next=wr_binary+1'b1;
 always @(posedge write_clk)begin
  if(write_reset)begin wr_binary<=0;wr_gray<=0;rd_meta<=0;rd_sync<=0;end
  else begin
   rd_meta<=rd_gray;rd_sync<=rd_meta;
   if(ce_in && !full)begin
    entries[wr_binary[2:0]]<={hs_in,vs_in,de_in,r_in,g_in,b_in};
    wr_binary<=wr_next;wr_gray<=(wr_next>>1)^wr_next;
   end
  end
 end
 wire empty=rd_gray==wr_sync;
 wire [3:0] rd_next=rd_binary+1'b1;
 always @(posedge read_clk)begin
  if(read_reset)begin
   rd_binary<=0;rd_gray<=0;wr_meta<=0;wr_sync<=0;ce<=0;hs<=0;vs<=0;de<=0;red<=0;green<=0;blue<=0;
  end else begin
   wr_meta<=wr_gray;wr_sync<=wr_meta;ce<=!empty;
   if(!empty)begin
    {hs,vs,de,red,green,blue}<=entries[rd_binary[2:0]];
    rd_binary<=rd_next;rd_gray<=(rd_next>>1)^rd_next;
   end
  end
 end
endmodule
