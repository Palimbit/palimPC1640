// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// 800x600 output of the frame converter, capture included, with a frame
// memory of fixed latency. The guest goes through 200 lines, the changes
// between the BIOS and DOS, 350 lines, a black screen, no valid geometry, 720x350, a reset, and 200 lines again.
// Checks:
//  - from the first vertical sync on, every video clock of the test, sync and
//    data enable are those of VESA DMT 800x600 at 60 Hz (1056x628, HS 840-967,
//    VS 601-604, both positive), whatever the guest does;
//  - settled pictures show source row floor(line*height/600) on every line,
//    and the first and last canvas columns show the source edges;
//  - no line is missed;
//  - the output can change to TV and back, several times in a row and while
//    the picture source is in reset, and the picture is right again.
module pc1640_output_vga_tb;
 reg clk=0,video_clk=0;always #10.4167 clk=!clk;always #12.5 video_clk=!video_clk;
 reg cold_reset=1,source_reset=1,video_reset=1,vga=1;
 // Guest raster: 16 MHz dots, 60 Hz with either picture height.
 reg [1:0] div=0;reg [9:0] nx=0;reg [8:0] ny=0;reg [11:0] nw=640,nh=200;reg black=0;
 integer htotal=1018,vtotal=262;
 wire pixel_ce=div==0;
 always @(posedge clk)begin
  div<=div==2 ? 2'd0:div+2'd1;
  if(pixel_ce)begin
   if(nx>=10'(htotal-1))begin nx<=0;ny<=ny>=9'(vtotal-1) ? 9'd0:ny+9'd1;end else nx<=nx+10'd1;
  end
 end
 wire window=nx<10'(nw) && ny<9'(nh);
 function automatic [5:0] value(input integer row);value=6'(1+row%61);endfunction
 // Rows carry their number; the first and last columns carry 62 and 63.
 wire [5:0] v=!window || black ? 6'd0:nx==0 ? 6'd62:nx==10'(nw-1) ? 6'd63:value(integer'(ny));
 wire cap_valid,cap_urgent;wire [22:0] cap_address;wire [3:0] cap_words,cap_mask;wire [31:0] cap_data;
 reg cap_take=0,cap_done=0;
 wire out_valid;wire [22:0] out_address;wire [3:0] out_words;reg out_data_valid=0,out_done=0;reg [31:0] out_data=0;
 reg out_ready=0;
 wire [5:0] red,green,blue;wire hs,vs,cs,pce,pde,phs,pf;wire [31:0] published,dropped,missed;
 pc1640_output #(.TV_DIVIDE(4)) dut(.clk(clk),.cold_reset(cold_reset),.source_reset(source_reset),.pixel_ce(pixel_ce),.window(window),
  .native_x(nx),.native_y(ny),.native_width(nw),.native_height(nh),.native_red({v[5:4],4'b0}),.native_green({v[3:2],4'b0}),.native_blue({v[1:0],4'b0}),
  .native_irgb200(1'b0),.native_mono(1'b0),.video_clk(video_clk),.video_reset(video_reset),.vga(vga),.tv_pal(1'b1),.tv_safe(1'b1),
  .osd_write(1'b0),.osd_enabled(1'b0),.osd_address(11'b0),.osd_data(8'b0),
  .cap_valid(cap_valid),.cap_urgent(cap_urgent),.cap_ready(cap_valid),.cap_address(cap_address),.cap_words(cap_words),.cap_data(cap_data),
  .cap_mask(cap_mask),.cap_take(cap_take),.cap_done(cap_done),
  .out_valid(out_valid),.out_ready(out_ready),.out_address(out_address),.out_words(out_words),
  .out_data_valid(out_data_valid),.out_done(out_done),.out_data(out_data),
  .red(red),.green(green),.blue(blue),.hs(hs),.vs(vs),.cs(cs),.presentation_ce(pce),.presentation_de(pde),.presentation_hsync(phs),.presentation_field(pf),
  .published_frames(published),.dropped_frames(dropped),.missed_lines(missed));
 // One memory port shared by both sides; reads first; LATENCY clocks a job.
 localparam integer LATENCY=6;
 reg [31:0] memory[0:524287];integer state=0,left=0,wait_left=0;reg [18:0] address=0;
 always @(posedge clk)begin
  cap_take<=0;cap_done<=0;out_ready<=0;out_data_valid<=0;out_done<=0;
  case(state)
   // As in the controller: an urgent capture first, else the reader.
   0:if(out_valid && !(cap_valid && cap_urgent))begin out_ready<=1;address<=out_address[18:0];left<=int'(out_words);wait_left<=LATENCY;state<=1;end
     else if(cap_valid)begin address<=cap_address[18:0];left<=int'(cap_words);wait_left<=LATENCY;state<=3;end
   1:if(wait_left!=0)wait_left<=wait_left-1;else state<=2;
   2:begin out_data_valid<=1;out_data<=memory[address];address<=address+1'b1;left<=left-1;if(left==1)begin out_done<=1;state<=6;end end
   3:if(wait_left!=0)wait_left<=wait_left-1;else begin cap_take<=1;state<=4;end
   4:begin // the word is on cap_data during the take
     for(integer b=0;b<4;b=b+1)if(cap_mask[b])memory[address][b*8 +:8]<=cap_data[b*8 +:8];
     address<=address+1'b1;left<=left-1;if(left==1)begin cap_done<=1;state<=6;end else state<=5;end
   5:begin cap_take<=1;state<=4;end
   6:state<=7;
   default:state<=0;
  endcase
 end
 // The raster, clock by clock, from the first vertical sync.
 integer errors=0,h=0,l=0,checked=0;reg locked=0,vs_before=1;
 wire e_hs=h>=840 && h<968,e_vs=l>=601 && l<605,e_de=h<800 && l<600;
 always @(posedge video_clk)if(!video_reset)begin
  vs_before<=vs;
  if(!vga)locked<=0;else
  if(!locked)begin if(vs && !vs_before)begin locked<=1;h<=1;l<=601;end end
  else begin
   checked<=checked+1;
   if(hs!=e_hs || phs!=e_hs || vs!=e_vs || pde!=e_de || !pce)begin
    errors=errors+1;if(errors<20)$display("ERROR raster at line %0d dot %0d: hs=%b/%b vs=%b/%b de=%b/%b ce=%b",l,h,hs,e_hs,vs,e_vs,pde,e_de,pce);end
   if(h==1055)begin h<=0;l<=l==627 ? 0:l+1;end else h<=h+1;
  end
 end
 integer middle[0:599],left_edge[0:599],right_edge[0:599];
 wire [5:0] shown={red[5:4],green[5:4],blue[5:4]};
 always @(posedge video_clk)if(locked && e_de)begin
  if(h==0)left_edge[l]=int'(shown);if(h==401)middle[l]=int'(shown);if(h==799)right_edge[l]=int'(shown);end
 task automatic frames(input integer n);
  integer k;for(k=0;k<n;k=k+1)begin @(posedge video_clk);while(!(locked && l==600 && h==0))@(posedge video_clk);end
 endtask
 task automatic picture(input string name,input integer height,input bit dark);
  integer i,bad;
  begin
   bad=0;frames(5);
   for(i=0;i<600;i=i+1)begin
    if(middle[i]!=(dark ? 0:int'(value(i*height/600))))begin bad=bad+1;if(bad<4)$display("ERROR %s line %0d shows %0d, expected %0d",name,i,middle[i],value(i*height/600));end
    if(!dark && (left_edge[i]!=62 || right_edge[i]!=63))begin bad=bad+1;if(bad<4)$display("ERROR %s line %0d edges %0d %0d",name,i,left_edge[i],right_edge[i]);end
   end
   errors=errors+bad;
   $display("%s: %0d wrong lines, %0d frames published, %0d dropped, %0d missed lines",name,bad,published,dropped,missed);
  end
 endtask
 task automatic select(input bit to_vga,input integer clocks);
  @(negedge video_clk);video_reset=1;repeat(40)@(negedge video_clk);vga=to_vga;repeat(40)@(negedge video_clk);
  if(to_vga)begin locked=0;vs_before=1;end
  video_reset=0;repeat(clocks)@(posedge video_clk);
 endtask
 initial begin
  repeat(20)@(posedge clk);cold_reset=0;repeat(20)@(posedge video_clk);video_reset=0;
  frames(2);source_reset=0;picture("640x200",200,0);
  // From the BIOS to DOS: 350 lines for 170 ms, 200 lines, then 350 for good.
  nh=350;vtotal=364;htotal=744;#170_000_000;
  nh=200;vtotal=262;htotal=1018;#1_300_000_000;
  nh=350;vtotal=364;htotal=744;picture("640x350",350,0);
  black=1;picture("640x350 black",350,1);black=0;
  nw=0;nh=0;frames(4);
  nw=720;nh=350;htotal=744;picture("720x350",350,0);
  source_reset=1;frames(3);nw=640;nh=200;vtotal=262;htotal=1018;source_reset=0;picture("640x200 after reset",200,0);
  select(0,3000000);select(1,500);select(0,500);select(1,700000);picture("640x200 after TV",200,0);
  source_reset=1;select(0,400000);select(1,1000);source_reset=0;nh=350;vtotal=364;htotal=744;
  select(0,1000);select(1,1000);picture("640x350 after changes in reset",350,0);
  if(missed!=0)begin errors=errors+1;$display("ERROR %0d missed lines",missed);end
  if(checked<60000000)begin errors=errors+1;$display("ERROR only %0d clocks checked",checked);end
  if(errors!=0)$fatal(1,"%0d errors",errors);
  $display("PASS: %0d video clocks checked",checked);$finish;
 end
endmodule
