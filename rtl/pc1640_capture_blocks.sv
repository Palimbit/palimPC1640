// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Frame capture of the video output: IGA RGB -> short SDRAM writes.
// Four pixels per 32-bit word, four words per block. Two compact M9K banks
// hold sixteen blocks; full frames belong in external SDRAM, not block RAM.
module pc1640_capture_blocks(
 input wire clk,reset,enabled,frame_start,frame_end,input wire [1:0] frame_slot,
 input wire pixel_ce,active,input wire [9:0] x,input wire [8:0] y,input wire [5:0] rgb,
 /* verilator lint_off UNUSEDSIGNAL */ output wire cap_valid,input wire cap_ready,output wire [22:0] cap_address, /* verilator lint_on UNUSEDSIGNAL */ // cap_ready is read only by the simulation assertion; the bus takes with cap_take
 output wire [3:0] cap_words,output wire [31:0] cap_data,output wire [3:0] cap_mask,
 input wire cap_take,cap_done,
 output reg frame_done,output reg frame_dropped,output reg [9:0] width,height,
 output wire empty,output wire [4:0] queued_blocks
);
 (* ramstyle="M9K" *) reg [31:0] words[0:63],headers[0:15];
 /* verilator lint_off UNUSEDSIGNAL */ reg [31:0] word_q,hq; /* verilator lint_on UNUSEDSIGNAL */ // the two top bits of a header are spare
 reg [3:0] wrptr,rdptr;reg [4:0] level;reg head_ready;reg [1:0] read_word;
 reg [31:0] pack;reg [1:0] byte_count,block_count;reg [22:0] block_address;
 reg previous_active,end_pending;
 wire full=level==16 && !cap_done;
 assign empty=level==0;assign queued_blocks=level;
 assign cap_valid=level!=0 && head_ready;
 assign cap_address=hq[22:0];assign cap_words={1'b0,hq[25:23]}+4'd1;
 assign cap_data=word_q;
 assign cap_mask={2'b0,read_word}+4'd1==cap_words ? hq[29:26]:4'hf;
 wire sample=pixel_ce && active && enabled && (!frame_dropped || frame_start) && !frame_end;
 wire line_end=(pixel_ce && previous_active && !active) || frame_end;
 reg word_push,header_push;reg [31:0] word_value,header_value;
 reg [1:0] word_lane;reg [3:0] last_mask;
 wire [22:0] pixel_address=23'h200000 | {4'b0,frame_slot,17'b0} | {6'b0,y,8'b0} | {15'b0,x[9:2]};
 always @*begin
  word_push=0;header_push=0;word_lane=block_count;word_value=pack;last_mask=15;
  header_value={2'b0,last_mask,1'b0,block_count,block_address};
  if(sample && byte_count==3)begin
   word_push=1;word_value={2'b0,rgb,pack[23:0]};
   if(block_count==3)header_push=1;
  end
  if(line_end && (enabled || frame_end) && !frame_dropped)begin
   if(byte_count!=0)begin
    word_push=1;last_mask=(4'b0001<<byte_count)-1'b1;
    header_value={2'b0,last_mask,1'b0,block_count,block_address};header_push=1;
   end else if(block_count!=0)begin
    header_value={2'b0,4'hf,1'b0,(block_count-2'd1),block_address};header_push=1;
   end
  end
 end
 // Prefetch on the accepting edge: the next payload is available even when
 // a downstream burst packer consumes one word every service clock.
 wire [1:0] next_read_word=read_word+{1'b0,(cap_take && !cap_done)};
 always @(posedge clk)begin
  word_q<=words[{rdptr,next_read_word}];hq<=headers[rdptr];
  if(word_push && !full)words[{wrptr,word_lane}]<=word_value;
  if(header_push && !full)headers[wrptr]<=header_value;
 end
 always @(posedge clk)begin
  if(reset)begin
   wrptr<=0;rdptr<=0;level<=0;head_ready<=0;read_word<=0;
   pack<=0;byte_count<=0;block_count<=0;block_address<=0;
   previous_active<=0;end_pending<=0;frame_done<=0;frame_dropped<=0;width<=0;height<=0;
  end else begin
   frame_done<=0;head_ready<=level!=0;
   case({header_push && !full,cap_done})
    2'b10:level<=level+1'b1;2'b01:level<=level-1'b1;default:begin end
   endcase
   if(cap_done)begin rdptr<=rdptr+1'b1;read_word<=0;head_ready<=0;end
   else if(cap_take)read_word<=read_word+1'b1;
   if(header_push && !full)wrptr<=wrptr+1'b1;
   if((word_push || header_push) && full)frame_dropped<=1;
   if(frame_start)begin byte_count<=0;block_count<=0;pack<=0;frame_dropped<=0;width<=0;height<=0;end
   if(pixel_ce)previous_active<=active && enabled;
   if(sample)begin
    if(frame_start || x+10'd1>width)width<=x+10'd1;
    if(frame_start || {1'b0,y}+10'd1>height)height<={1'b0,y}+10'd1;
    if(byte_count==0)begin
     pack<={24'b0,2'b0,rgb};
     if(block_count==0)block_address<=pixel_address;
    end else if(byte_count==1)pack[15:8]<={2'b0,rgb};
    else if(byte_count==2)pack[23:16]<={2'b0,rgb};
    else begin pack<=0;block_count<=block_count+1'b1;end
    byte_count<=byte_count+1'b1;
   end
   if(line_end)begin byte_count<=0;block_count<=0;pack<=0;end
   if(frame_end)end_pending<=1;
   if(end_pending && level==0 && byte_count==0 && block_count==0)begin frame_done<=1;end_pending<=0;end
`ifndef SYNTHESIS
   assert(!cap_ready || cap_valid)else $fatal(1,"capture accepted invalid header");
   assert(!cap_done || level!=0)else $fatal(1,"capture completion with empty FIFO");
`endif
  end
 end
endmodule
