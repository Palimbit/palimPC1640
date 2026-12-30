// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Frame reader of the video output. Frame metadata and line jobs cross as held
// bundles qualified by toggles. Two external mixed-width line RAM banks let
// the pixel clock repeat/scale lines without rereading SDRAM for every pixel.
module pc1640_output_reader(
 input wire service_clk,cold_reset,video_cold_reset,
 input wire publish_toggle,input wire [1:0] publish_slot,input wire [9:0] publish_width,publish_height,
 output reg publish_ack,
 input wire video_clk,video_reset,pixel_ce,suspend,vga,active,field_start,line_start,field,
 input wire [9:0] x,y,canvas_width,canvas_height,
 /* verilator lint_off UNUSEDSIGNAL */ output wire interlaced,output wire [11:0] pixel_address,input wire [7:0] pixel_data, /* verilator lint_on UNUSEDSIGNAL */ // a pixel is six of the eight bits read from the line memory
 output wire [5:0] red_delayed,green_delayed,blue_delayed,
 output reg [31:0] missed_lines,
 output wire out_valid,input wire out_ready,output wire [22:0] out_address,output wire [3:0] out_words,
 input wire out_data_valid,out_done,input wire [31:0] out_data,
 output wire line_write,output wire [9:0] line_address,output wire [31:0] line_data
);
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg done_meta,done_sync;
 wire pub_sync;
 // Capture the held payload at the destination clock. At the enabled use
 // below, two toggle stages guarantee this bank has sampled a settled word
 // on the PREVIOUS destination edge. Direct source-to-bank nets are bounded
 // separately; only this first asynchronous sampling stage is excepted.
 wire [1:0] pub_slot_meta;wire [9:0] pub_width_meta,pub_height_meta;
 pc1640_output_payload_rx #(.WIDTH(22),.ASYNC_RESET(1)) publish_rx(
  .clk(video_clk),.reset(video_cold_reset),.toggle_in(publish_toggle),
  .word_in({publish_slot,publish_width,publish_height}),.toggle_sync(pub_sync),
  .word_meta({pub_slot_meta,pub_width_meta,pub_height_meta}));
 reg front_valid;reg [1:0] front_slot;reg [9:0] source_width,source_height;
 reg [2:0] row_valid;reg [8:0] row_y[0:2];
 // Output canvases are 640, 720 or 800 pixels wide. The horizontal remainder
 // is always < canvas_width, so its eleventh stored bit is unreachable.
 reg [9:0] sx;reg [8:0] sy;reg [9:0] x_error;reg [10:0] y_error;
 reg read_ready_delayed;
 reg req_toggle;reg [1:0] req_buffer,req_slot;reg [8:0] req_y;reg [9:0] req_width;
 reg done_seen;
 reg service_done;
 wire row0=row_valid[0] && row_y[0]==sy;
 wire row1=row_valid[1] && row_y[1]==sy;
 wire row2=row_valid[2] && row_y[2]==sy;
 wire row_ready=row0 || row1 || row2;
 wire [1:0] selected=row0 ? 2'd0:row1 ? 2'd1:2'd2;
 // The picture kind is held in a register: it changes only with a new
 // publication, one clock before any line or request depends on it.
 reg interlaced_held;
 assign interlaced=interlaced_held;
 // A progressive TV picture with no more lines than the canvas is shown line
 // for line, centred: lead blank lines, then one source line per line.
 // Taller and interlaced pictures are rescaled by the DDA below.
 reg [9:0] canvas_line;
 wire unity=!vga && !interlaced && source_height<=canvas_height;
 /* verilator lint_off UNUSEDSIGNAL */ wire [9:0] lead_twice=canvas_height-source_height; /* verilator lint_on UNUSEDSIGNAL */ // halved: bit 0 is dropped
 wire [8:0] lead=lead_twice[9:1];
 wire shown=!unity || (canvas_line>={1'b0,lead} && {1'b0,sy}<source_height);
 wire [10:0] sum_x=(line_start ? 11'd0:{1'b0,x_error})+{1'b0,source_width};
 wire [10:0] twice_width={canvas_width,1'b0};
 wire [1:0] step_x=sum_x>=twice_width ? 2'd2:sum_x>={1'b0,canvas_width} ? 2'd1:2'd0;
 wire [10:0] sum_y=y_error+(interlaced ? {source_height,1'b0}:{1'b0,source_height});
 wire [10:0] twice_height={canvas_height,1'b0};
 wire [1:0] step_y=sum_y>=twice_height ? 2'd2:sum_y>={1'b0,canvas_height} ? 2'd1:2'd0;
 wire [8:0] next_y=unity ? sy+{8'b0,canvas_line>={1'b0,lead}}:sy+{7'b0,step_y};
 wire [10:0] next_error=sum_y-(step_y==2 ? twice_height:step_y==1 ? {1'b0,canvas_height}:11'd0);
 wire [10:0] second_sum=next_error+(interlaced ? {source_height,1'b0}:{1'b0,source_height});
 wire [1:0] second_step=second_sum>=twice_height ? 2'd2:second_sum>={1'b0,canvas_height} ? 2'd1:2'd0;
 wire [8:0] future1=interlaced ? sy+{7'b0,step_y}:sy+9'd1;
 wire [8:0] future2=interlaced ? next_y+{7'b0,second_step}:sy+9'd2;
 reg first_ready,second_ready,target_ready,buffer_available;reg [8:0] target_y;reg [1:0] target_buffer;
 always @*begin
  first_ready=0;second_ready=0;target_buffer=0;buffer_available=0;
  for(integer i=0;i<3;i=i+1)begin
   if(row_valid[i] && row_y[i]==future1)first_ready=1;
   if(row_valid[i] && row_y[i]==future2)second_ready=1;
   if(!buffer_available && (!row_valid[i] || (row_y[i]!=sy && row_y[i]!=future1 && row_y[i]!=future2)))begin target_buffer=2'(i);buffer_available=1;end
  end
  target_y=!row_ready ? sy:!first_ready ? future1:future2;
  target_ready=row_ready && first_ready && second_ready;
 end
 wire request_busy=req_toggle!=done_sync;
 assign pixel_address={selected,(line_start ? 10'd0:sx)};
 assign red_delayed=read_ready_delayed ? {pixel_data[5:4],pixel_data[5:4],pixel_data[5:4]}:6'b0;
 assign green_delayed=read_ready_delayed ? {pixel_data[3:2],pixel_data[3:2],pixel_data[3:2]}:6'b0;
 assign blue_delayed=read_ready_delayed ? {pixel_data[1:0],pixel_data[1:0],pixel_data[1:0]}:6'b0;
 always @(posedge video_clk or posedge video_cold_reset)begin
  if(video_cold_reset)begin
   done_meta<=0;done_sync<=0;publish_ack<=0;front_valid<=0;interlaced_held<=0;
   front_slot<=0;source_width<=0;source_height<=0;row_valid<=0;sx<=0;sy<=0;x_error<=0;y_error<=0;canvas_line<=0;
   read_ready_delayed<=0;missed_lines<=0;req_toggle<=0;req_buffer<=0;req_slot<=0;req_y<=0;req_width<=0;done_seen<=0;
   for(integer i=0;i<3;i=i+1)begin row_y[i]<=0;end
  end else begin
   done_meta<=service_done;done_sync<=done_meta;
   interlaced_held<=!vga && source_height>240;
   if(pixel_ce)read_ready_delayed<=row_ready && front_valid && shown;
   if(done_sync!=done_seen)begin
    done_seen<=done_sync;row_valid[req_buffer]<=req_slot==front_slot;row_y[req_buffer]<=req_y;
    // A new publication clears every row below. A late job for the previous
    // front slot stays invalid, so the rows need no slot tags.
   end
   if(pixel_ce && field_start)begin
    sx<=0;sy<=0;x_error<=0;y_error<=field ? {1'b0,source_height}:11'b0;canvas_line<=0;
    if(pub_sync!=publish_ack)begin
     publish_ack<=pub_sync;front_slot<=pub_slot_meta;source_width<=pub_width_meta;source_height<=pub_height_meta;
     front_valid<=pub_width_meta!=0 && pub_width_meta<=800 && pub_height_meta!=0 && pub_height_meta<=512;
     row_valid<=0;y_error<=field ? {1'b0,pub_height_meta}:11'b0;
    end
   end else begin
    if(pixel_ce && line_start)begin sx<=0;x_error<=0;end
    if(pixel_ce && active && !video_reset && !suspend)begin
     sx<=(line_start ? 10'd0:sx)+{8'b0,step_x};
     x_error<=10'(sum_x-(step_x==2 ? twice_width:step_x==1 ? {1'b0,canvas_width}:11'd0));
     if(x+10'd1==canvas_width)begin
      sy<=next_y;y_error<=sum_y-(step_y==2 ? twice_height:step_y==1 ? {1'b0,canvas_height}:11'd0);
      canvas_line<=canvas_line+1'b1;
     end
     if(x==0 && !row_ready && front_valid && shown)missed_lines<=missed_lines+1'b1;
    end
    // DDA operands and the job payload update only on converted pixels;
    // CDC and burst completion run on every clock.
    if(pixel_ce && front_valid && !request_busy && done_sync==done_seen && !target_ready && buffer_available && {1'b0,target_y}<source_height && !video_reset && !suspend)begin
     req_toggle<=!req_toggle;req_buffer<=target_buffer;req_slot<=front_slot;req_y<=target_y;req_width<=source_width;
     row_valid[target_buffer]<=0;
    end
   end
   // Preserve in-flight mailbox toggles when changing physical output clocks.
   if(video_reset || suspend)begin
    row_valid<=0;front_valid<=0;read_ready_delayed<=0;
    // Drain publications while bypassed, retaining the mailbox and any burst
    // already accepted by SDRAM. A fresh converted frame is required on return.
    if(suspend)publish_ack<=pub_sync;
   end
   // Bypass invalidates every row/front. DDA coordinates are unobserved until
   // the next field-boundary publication resets them. Keep their reset shared
   // with the raster instead of adding a second reset control to 41 flip-flops.
   if(video_reset)begin sx<=0;sy<=0;x_error<=0;y_error<=0;canvas_line<=0;end
  end
 end
 wire req_sync;wire [1:0] job_slot_meta,job_buffer_meta;
 wire [8:0] job_y_meta;wire [9:0] job_width_meta;
 pc1640_output_payload_rx #(.WIDTH(23)) job_rx(
  .clk(service_clk),.reset(cold_reset),.toggle_in(req_toggle),
  .word_in({req_slot,req_buffer,req_y,req_width}),.toggle_sync(req_sync),
  .word_meta({job_slot_meta,job_buffer_meta,job_y_meta,job_width_meta}));
 reg [1:0] state;localparam [1:0] IDLE=0,ISSUE=1,WAIT_DATA=2;
 // Jobs are issued only for a validated width <= 800: at most 200 words.
 reg seen_req,job_toggle;reg [1:0] job_buffer;reg [22:0] job_base;reg [7:0] remaining,word_index;
 assign out_valid=state==ISSUE;
 assign out_address=job_base+{15'b0,word_index};
 assign out_words=remaining>=8 ? 4'd8:remaining[3:0];
 assign line_write=state==WAIT_DATA && out_data_valid;
 assign line_address={job_buffer,word_index};assign line_data=out_data;
 always @(posedge service_clk)begin
  if(cold_reset)begin state<=IDLE;seen_req<=0;job_toggle<=0;job_buffer<=0;job_base<=0;remaining<=0;word_index<=0;service_done<=0;
  end
  else begin
   case(state)
    IDLE:if(req_sync!=seen_req)begin
`ifndef SYNTHESIS
     assert(job_width_meta!=0 && job_width_meta<=800)else $error("invalid presentation job width");
`endif
     seen_req<=req_sync;job_toggle<=req_sync;job_buffer<=job_buffer_meta;
     job_base<=23'h200000 | {4'b0,job_slot_meta,17'b0} | {6'b0,job_y_meta,8'b0};
     remaining<=8'(({1'b0,job_width_meta}+11'd3)>>2);word_index<=0;state<=ISSUE;
    end
    ISSUE:if(out_ready)state<=WAIT_DATA;
    WAIT_DATA:begin
     if(out_data_valid)word_index<=word_index+1'b1;
     if(out_done)begin
      if(remaining<=8)begin service_done<=job_toggle;state<=IDLE;end
      else begin remaining<=remaining-8'd8;state<=ISSUE;end
     end
    end
    default:state<=IDLE;
   endcase
  end
 end
 wire unused=^y;
endmodule

// Held-word receiver, used with a sender that holds word_in and toggle_in
// until the consumer acknowledges. The consumer checks toggle_sync and uses
// word_meta at a later rising edge, as in the two call sites above. A direct
// net bound shorter than one destination period is part of this contract.
module pc1640_output_payload_rx #(parameter integer WIDTH=1,parameter bit ASYNC_RESET=0)(
 input wire clk,reset,toggle_in,input wire [WIDTH-1:0] word_in,
 output reg toggle_sync,
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) output reg [WIDTH-1:0] word_meta
);
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg toggle_meta;
 generate if(ASYNC_RESET)begin:async_release
  always @(posedge clk or posedge reset)begin
   if(reset)begin toggle_meta<=0;toggle_sync<=0;word_meta<=0;end
   else begin toggle_meta<=toggle_in;toggle_sync<=toggle_meta;word_meta<=word_in;end
  end
 end else begin:sync_release
  always @(posedge clk)begin
   if(reset)begin toggle_meta<=0;toggle_sync<=0;word_meta<=0;end
   else begin toggle_meta<=toggle_in;toggle_sync<=toggle_meta;word_meta<=word_in;end
  end
 end endgenerate
endmodule
