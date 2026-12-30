// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// TV presentation of the frame converter: raster, reader and line memory,
// with a frame memory that answers every line job at once. Each source row
// holds one pixel value, 1 + row mod 63, so black (0) is never a row.
// Checks, per case, two fields after the settings change:
//  - every pixel enable is DIVIDE video clocks after the previous one;
//  - a picture of up to 240 lines that fits the canvas is shown line for
//    line: lead blank lines, the rows 0..H-1 once each in order, then blank;
//  - a taller picture (DDA) shows rows in order, starting at row 0.
module pc1640_output_reader_tb #(parameter integer DIVIDE=1);
 reg clk=0,video_clk=0;
 always #10.4167 clk=!clk;
 always #(37.037/DIVIDE) video_clk=!video_clk;
 reg cold_reset=1,video_reset=1,tv_pal=1,tv_safe=1;
 reg [1:0] phase=0;
 always @(posedge video_clk)if(video_reset || phase==2'(DIVIDE-1))phase<=0;else phase<=phase+1'b1;
 wire pixel_ce=phase==0;
 reg publish_toggle=0;reg [9:0] publish_height=200;wire publish_ack;
 wire interlaced,active,field_start,line_start,field,hsync,vsync,csync_n;
 wire [9:0] x,y,canvas_width,canvas_height;
 pc1640_output_timing timing(.clk(video_clk),.reset(video_reset),.pixel_ce(pixel_ce),.vga(1'b0),.interlaced(interlaced),
  .tv_pal(tv_pal),.tv_safe(tv_safe),.active(active),.hsync(hsync),.vsync(vsync),.csync_n(csync_n),.field_start(field_start),
  .line_start(line_start),.field(field),.x(x),.y(y),.canvas_width(canvas_width),.canvas_height(canvas_height));
 wire [11:0] pixel_address;wire [7:0] pixel_data;wire [5:0] red,green,blue;wire [31:0] missed_lines;
 wire out_valid,line_write;wire [22:0] out_address;wire [3:0] out_words;wire [9:0] line_address;wire [31:0] line_data;
 reg out_data_valid=0,out_done=0;reg [31:0] out_data=0;
 pc1640_output_reader reader(.service_clk(clk),.cold_reset(cold_reset),.video_cold_reset(cold_reset),
  .publish_toggle(publish_toggle),.publish_slot(2'd0),.publish_width(10'd640),.publish_height(publish_height),.publish_ack(publish_ack),
  .video_clk(video_clk),.video_reset(video_reset),.pixel_ce(pixel_ce),.suspend(1'b0),.vga(1'b0),.active(active),
  .field_start(field_start),.line_start(line_start),.field(field),.x(x),.y(y),.canvas_width(canvas_width),.canvas_height(canvas_height),
  .interlaced(interlaced),.pixel_address(pixel_address),.pixel_data(pixel_data),
  .red_delayed(red),.green_delayed(green),.blue_delayed(blue),.missed_lines(missed_lines),
  .out_valid(out_valid),.out_ready(1'b1),.out_address(out_address),.out_words(out_words),
  .out_data_valid(out_data_valid),.out_done(out_done),.out_data(out_data),
  .line_write(line_write),.line_address(line_address),.line_data(line_data));
 pc1640_output_line_ram line_ram(.write_clk(clk),.write(line_write),.write_address(line_address),.write_data(line_data),
  .read_clk(video_clk),.read_enable(pixel_ce),.read_address(pixel_address),.read_data(pixel_data));
 // Frame memory: row = address bits 16:8 of the job; every word the same.
 integer words_left=0;reg [8:0] job_row=0;
 function automatic [7:0] value(input [8:0] row);value=8'(1+row%63);endfunction
 always @(posedge clk)begin
  out_done<=0;out_data_valid<=0;
  if(out_valid && words_left==0)begin words_left<=out_words;job_row<=out_address[16:8];end
  else if(words_left>0)begin
   out_data_valid<=1;out_data<={4{value(job_row)}};words_left<=words_left-1;
   if(words_left==1)out_done<=1;
  end
 end
 // Enable spacing.
 integer since=0;
 always @(posedge video_clk)begin
  if(video_reset)since<=0;
  else if(pixel_ce)begin
   if(since!=0 && since!=DIVIDE)$fatal(1,"pixel enable after %0d clocks, expected %0d",since,DIVIDE);
   since<=1;
  end else since<=since+1;
 end
 // One sample per canvas line, from the middle of the line.
 integer shown[0:599];integer lines_seen=0;reg recording=0;
 wire [5:0] pixel={red[5:4],green[5:4],blue[5:4]};
 always @(posedge video_clk)if(pixel_ce && active && x==10'd321 && recording)begin shown[y]=pixel;lines_seen=lines_seen+1;end
 task automatic wait_fields(input integer n);
  integer k;begin for(k=0;k<n;k=k+1)begin @(posedge video_clk);while(!(pixel_ce && field_start))@(posedge video_clk);end end
 endtask
 integer errors=0;
 task automatic run_case(input pal,input safe,input integer height);
  integer l,lead,first,last,previous,i;
  begin
   tv_pal=pal;tv_safe=safe;publish_height=10'(height);
   @(posedge clk);publish_toggle=!publish_toggle;
   wait_fields(3);
   for(i=0;i<600;i=i+1)shown[i]=-1;
   lines_seen=0;recording=1;wait_fields(1);recording=0;
   if(height<=240 && height<=canvas_height)begin
    lead=(canvas_height-height)/2;
    for(l=0;l<canvas_height;l=l+1)begin
     if(l<lead || l>=lead+height)begin if(shown[l]!=0)begin errors=errors+1;$display("ERROR pal=%0d safe=%0d H=%0d line %0d shows %0d, expected blank",pal,safe,height,l,shown[l]);end end
     else if(shown[l]!=value(9'(l-lead)))begin errors=errors+1;$display("ERROR pal=%0d safe=%0d H=%0d line %0d shows %0d, expected row %0d",pal,safe,height,l,shown[l],l-lead);end
    end
    $display("case pal=%0d safe=%0d H=%0d: canvas %0d lines, lead %0d, line for line",pal,safe,height,canvas_height,lead);
   end else begin
    first=shown[0];previous=0;
    if(first!=value(0))begin errors=errors+1;$display("ERROR DDA first line shows %0d",first);end
    for(l=0;l<canvas_height;l=l+1)if(shown[l]<=0)begin errors=errors+1;$display("ERROR DDA line %0d blank",l);end
    $display("case pal=%0d safe=%0d H=%0d: canvas %0d lines, rescaled, last line shows %0d",pal,safe,height,canvas_height,shown[canvas_height-1]);
   end
   if(lines_seen!=canvas_height)begin errors=errors+1;$display("ERROR %0d lines sampled, canvas %0d",lines_seen,canvas_height);end
  end
 endtask
 initial begin
  repeat(20)@(posedge clk);cold_reset=0;
  repeat(10)@(posedge video_clk);video_reset=0;
  run_case(1,1,200);run_case(1,0,200);run_case(0,0,200);run_case(0,1,200);run_case(0,0,240);run_case(0,1,240);
  if(missed_lines!=0)begin errors=errors+1;$display("ERROR %0d missed lines",missed_lines);end
  if(errors!=0)$fatal(1,"%0d errors",errors);
  $display("PASS DIVIDE=%0d",DIVIDE);
  $finish;
 end
endmodule
