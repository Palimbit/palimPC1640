// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// Video clock selection of MiSTer against a model of the PLL and of its
// reconfiguration block: the block holds "busy" after the start word, then
// the PLL loses lock and gets it back later at the rate written. The model
// starts with N=2 and M=54, as the Fitter builds the 54 MHz PLL.
// Cases: the PLL's own rate at power-up, 800x600 already in the settings,
// changes in close succession, changes during a change, and a reset in one.
// Checks: the video side runs only with the rate that "vga" announces and
// with the PLL locked, "vga" changes only while it is held, nothing is
// written without a request, and the last request always wins.
module pc1640_mister_video_rate_tb;
 reg clk=0;always #10.4167 clk=!clk;
 reg reset=1,request=0,locked=0;reg busy=0;
 wire write,vga,running;wire [5:0] address;wire [31:0] data;
 pc1640_mister_video_rate dut(.clk(clk),.reset(reset),.vga_request(request),.pll_locked(locked),.busy(busy),
  .write(write),.address(address),.data(data),.vga(vga),.running(running));
 function automatic integer divisor(input [31:0] w);
  divisor=int'(w[15:8])+int'(w[7:0]);
  if(w[16] || w[17]!=divisor[0] || int'(w[15:8])-int'(w[7:0])!=int'(w[17]))$fatal(1,"counter word %h",w);
 endfunction
 integer n=2,m=54,c=25,next_n=2,next_m=54,next_c=25,starts=0,writes=0;reg vga_before=0,running_before=0;
 integer mhz;assign mhz=50*m/(n*c);
 always @(posedge clk)begin
  if(write && !busy)begin
   writes<=writes+1;
   case(address)
    3:next_n=data==32'h0001_0000 ? 1:divisor(data);
    4:next_m=divisor(data);
    5:begin if(data[31:18]!=0)$fatal(1,"counter selection %h",data);next_c=divisor(data);end
    2:begin starts<=starts+1;change();end
    default:$fatal(1,"address %0d",address);
   endcase
  end
  if(!reset)begin
   if(running && !running_before && (mhz!=(vga ? 40:54) || !locked))$fatal(1,"video released at %0d MHz, vga=%b locked=%b",mhz,vga,locked);
   if((vga!=vga_before) && running)$fatal(1,"vga changed with the video side running");
   if(write && running)$fatal(1,"write with the video side running");
  end
  vga_before<=vga;running_before<=running;
 end
 task automatic change();
  fork begin
   busy<=1;repeat(60)@(posedge clk);locked<=0;n=next_n;m=next_m;c=next_c;
   repeat(20)@(posedge clk);busy<=0;repeat(3000)@(posedge clk);locked<=1;
  end join_none
 endtask
 task automatic settle(input integer want,input integer changes,input string name);
  integer t;
  begin
   t=0;repeat(3)@(posedge clk);
   while(!(running && vga==request && !write && !busy))begin @(posedge clk);t=t+1;if(t>200000)$fatal(1,"%s: never settled",name);end
   repeat(5000)@(posedge clk);
   if(!running || mhz!=want || starts!=changes)$fatal(1,"%s: %0d MHz, %0d changes",name,mhz,starts);
   $display("%s: %0d MHz, N=%0d M=%0d C=%0d, %0d changes so far",name,mhz,n,m,c,starts);
  end
 endtask
 initial begin
  repeat(50)@(posedge clk);reset=0;repeat(500)@(posedge clk);locked=1;
  settle(54,0,"scaler or TV at power-up");
  request=1;settle(40,1,"800x600");
  request=0;settle(54,2,"back to TV");
  // Settings with 800x600 arrive before the PLL has locked.
  reset=1;locked=0;n=2;m=54;c=25;next_n=2;next_m=54;next_c=25;request=1;repeat(20)@(posedge clk);reset=0;repeat(500)@(posedge clk);locked=1;
  settle(40,3,"800x600 saved");
  // Back and forth faster than the clock can change: the last one stays.
  repeat(7)begin request=!request;repeat(700)@(posedge clk);end
  request=0;repeat(10)@(posedge clk);
  begin integer t;t=0;while(!(running && !vga))begin @(posedge clk);t=t+1;if(t>200000)$fatal(1,"succession never settled");end end
  repeat(9000)@(posedge clk);if(mhz!=54 || !running || vga)$fatal(1,"succession ends at %0d MHz",mhz);
  $display("changes in succession: 54 MHz, %0d changes so far",starts);
  // A request in the middle of a change.
  request=1;wait(!locked);request=0;repeat(30000)@(posedge clk);
  if(mhz!=54 || !running || vga)$fatal(1,"request during a change ends at %0d MHz",mhz);
  $display("request during a change: 54 MHz, %0d changes so far",starts);
  $display("PASS: %0d writes",writes);$finish;
 end
endmodule
