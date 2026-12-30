// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// MiSTer native raster queue, 48 MHz to 54 MHz. Pixels written at the
// 16.257 MHz dot-clock accumulator rate and at the 24 MHz startup rate must
// come out in order, none lost, none repeated, one enable each.
module pc1640_mister_video_cross_tb;
 reg write_clk=0,read_clk=0;
 always #10.4167 write_clk=!write_clk;
 always #9.2593 read_clk=!read_clk;
 reg write_reset=1,read_reset=1,ce=0;reg [26:0] word=0;
 wire out_ce,hs,vs,de;wire [7:0] r,g,b;
 pc1640_mister_video_cross dut(.write_clk(write_clk),.write_reset(write_reset),.ce_in(ce),.hs_in(word[26]),.vs_in(word[25]),.de_in(word[24]),
  .r_in(word[23:16]),.g_in(word[15:8]),.b_in(word[7:0]),.read_clk(read_clk),.read_reset(read_reset),
  .ce(out_ce),.hs(hs),.vs(vs),.de(de),.red(r),.green(g),.blue(b));
 integer sent=0,received=0,accumulator=0,rate=16257000;
 always @(posedge write_clk)if(!write_reset)begin
  if(accumulator+rate>=48000000)begin ce<=1;accumulator<=accumulator+rate-48000000;end
  else begin ce<=0;accumulator<=accumulator+rate;end
  if(ce)begin word<=27'(word*27'd1664525+27'd12345);sent<=sent+1;end
 end
 // The written word is the one present when ce is high.
 reg [26:0] queue[0:65535];
 always @(posedge write_clk)if(!write_reset && ce)begin queue[sent%65536]=word;end
 always @(posedge read_clk)if(!read_reset && out_ce)begin
  if({hs,vs,de,r,g,b}!==queue[received%65536])$fatal(1,"pixel %0d out of order",received);
  received<=received+1;
 end
 initial begin
  repeat(4)@(posedge write_clk);write_reset=0;read_reset=0;
  repeat(200000)@(posedge write_clk);
  rate=24000000;repeat(200000)@(posedge write_clk);
  rate=0;repeat(100)@(posedge write_clk);
  if(received!=sent || sent<100000)$fatal(1,"sent %0d received %0d",sent,received);
  $display("PASS %0d pixels",received);$finish;
 end
endmodule
