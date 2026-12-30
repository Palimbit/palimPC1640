// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Triple-buffer ownership. The displayed slot and a pending publication are
// never written. Guest reset aborts/drains a partial frame without resetting
// the independent presentation clock or its in-flight publication mailbox.
module pc1640_output_capture(
 input wire clk,cold_reset,source_reset,pixel_ce,window,
 input wire [9:0] x,input wire [8:0] y,input wire [11:0] native_width,native_height,input wire [5:0] rgb,
 output reg publish_toggle,output reg [1:0] publish_slot,output reg [9:0] publish_width,publish_height,
 input wire publish_ack,
 output wire cap_valid,cap_urgent,input wire cap_ready,output wire [22:0] cap_address,
 output wire [3:0] cap_words,output wire [31:0] cap_data,output wire [3:0] cap_mask,input wire cap_take,cap_done,
 output reg [31:0] published_frames,dropped_frames
);
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg ack_meta,ack_sync;
 reg ack_seen;reg [1:0] front_slot,write_slot;reg capturing,draining,completed,aborted;
 reg [9:0] capture_width,capture_height;
 wire pending=publish_toggle!=ack_sync;
 wire geometry_ok=native_width!=0 && native_width<=720 && native_height!=0 && native_height<=512;
 wire start=pixel_ce && x==0 && y==0 && !source_reset && geometry_ok && !capturing && !draining && !completed;
 wire changed=native_width!={2'b0,capture_width} || native_height!={2'b0,capture_height};
 wire finish=capturing && (source_reset || changed || (pixel_ce && x==0 && {1'b0,y}>=capture_height));
 wire done,dropped;wire [9:0] width,height;wire [4:0] queued_blocks;
 assign cap_urgent=queued_blocks>=8;
 pc1640_capture_blocks queue(.clk(clk),.reset(cold_reset),.enabled(capturing || start),.frame_start(start),.frame_end(finish),.frame_slot(write_slot),
  .pixel_ce(pixel_ce),.active(window),.x(x),.y(y),.rgb(rgb),.cap_valid(cap_valid),.cap_ready(cap_ready),.cap_address(cap_address),
  .cap_words(cap_words),.cap_data(cap_data),.cap_mask(cap_mask),.cap_take(cap_take),.cap_done(cap_done),
  .frame_done(done),.frame_dropped(dropped),.width(width),.height(height),.empty(),.queued_blocks(queued_blocks));
 always @(posedge clk)begin
  if(cold_reset)begin
   ack_meta<=0;ack_sync<=0;ack_seen<=0;front_slot<=0;write_slot<=1;capturing<=0;draining<=0;completed<=0;aborted<=0;
   capture_width<=0;capture_height<=0;publish_toggle<=0;publish_slot<=0;publish_width<=0;publish_height<=0;published_frames<=0;dropped_frames<=0;
  end else begin
   ack_meta<=publish_ack;ack_sync<=ack_meta;
   if(ack_sync!=ack_seen)begin ack_seen<=ack_sync;front_slot<=publish_slot;end
   if(start)begin capturing<=1;aborted<=0;capture_width<=native_width[9:0];capture_height<=native_height[9:0];end
   if(finish)begin capturing<=0;draining<=1;aborted<=source_reset || changed;end
   if(done && draining)begin
    draining<=0;
    if(aborted || dropped || width!=capture_width || height!=capture_height)begin dropped_frames<=dropped_frames+1'b1;end
    else completed<=1;
   end
   // Wait an extra cycle after acknowledgement so front_slot is settled.
   if(completed && !pending && ack_sync==ack_seen)begin
    publish_slot<=write_slot;publish_width<=capture_width;publish_height<=capture_height;publish_toggle<=!publish_toggle;
    published_frames<=published_frames+1'b1;completed<=0;
    if(front_slot!=0 && write_slot!=0)write_slot<=0;
    else if(front_slot!=1 && write_slot!=1)write_slot<=1;else write_slot<=2;
   end
  end
 end
endmodule
