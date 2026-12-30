// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// pc1640_menu_board: the Drive B setting (status bits 28:27 in menu order
// 720K, 360K, Off; 3 is Off) gives floppy_b_disabled (no_drive[1] of the
// floppy controller) and floppy_b_40 (its b_40_cylinders), taken only while
// the CPU is in reset. requested[6], once Drive B On/Off, changes nothing.
// The other options keep their bits. Language, bits 9:7 in menu order English,
// German, French, Spanish, Danish, Swedish, Italian, Diagnostic, gives the
// eight settings of the links LK1-LK3, 7 down to 0, also taken in reset.
// pc1640_ndp_option (MiSTer 8087, status bit 29): a change of the selection
// gives one clock of restart, no restart while it stays; the socket takes the
// selection only while the CPU is in reset. Functional simulation only.
`timescale 1ns/1ps
module pc1640_menu_board_tb;
 reg clk=0;
 always #10 clk=~clk;
 reg reset=1,cpu_reset=0;reg [15:0] requested=0;reg [1:0] drive_b=0;
 wire hd_enabled,floppy_b_disabled,floppy_b_40,ems_enabled,video_fast;wire [2:0] links;wire [9:0] switches_on;wire [15:0] applied;
 pc1640_menu_board dut(.clk(clk),.reset(reset),.cpu_reset(cpu_reset),.requested(requested),.drive_b(drive_b),
  .hd_enabled(hd_enabled),.floppy_b_disabled(floppy_b_disabled),.floppy_b_40(floppy_b_40),.ems_enabled(ems_enabled),
  .video_fast(video_fast),.links(links),.switches_on(switches_on),.applied(applied));
 reg ndp_selected=0;wire ndp_fitted,ndp_restart;
 pc1640_ndp_option ndp(.clk(clk),.cold_reset(reset),.cpu_reset(cpu_reset),.selected(ndp_selected),.fitted(ndp_fitted),.restart(ndp_restart));
 int restarts=0;
 always @(posedge clk)if(ndp_restart)restarts++;
 task automatic ndp_change(input logic value);
  int prior;prior=restarts;
  ndp_selected=value;cycles(4);
  assert(restarts==prior+1)else $fatal(1,"8087 change to %b: %0d restarts",value,restarts-prior);checks++;
  assert(ndp_fitted==!value)else $fatal(1,"8087 socket changed before the reset");checks++;
  cycles(20);
  assert(restarts==prior+1)else $fatal(1,"8087 restart repeated");checks++;
  cpu_reset=1;cycles(1);cpu_reset=0;cycles(1);
  assert(ndp_fitted==value)else $fatal(1,"8087 socket not taken in reset");checks++;
 endtask
 int checks=0;
 task automatic cycles(input int n);repeat(n)@(negedge clk);endtask
 initial begin
  cycles(2);reset=0;cycles(2);
  assert(!floppy_b_disabled && !floppy_b_40)else $fatal(1,"default is not 720K");checks++;
  for(int code=0;code<16;code++)begin
   logic disabled,b40;
   drive_b=2'(code);requested=16'(code[2] ? 16'h0040:16'h0000)|(code[3] ? 16'h8020:16'h0000);
   disabled=code[1];b40=code[1:0]==1;
   // Not taken while the CPU runs.
   cycles(2);
   assert(floppy_b_disabled==dut.board[6] && floppy_b_40==dut.b_40)else $fatal(1,"outputs not from the held state");
   cpu_reset=1;cycles(1);cpu_reset=0;cycles(1);
   assert(floppy_b_disabled==disabled && floppy_b_40==b40 && hd_enabled==code[3] && ems_enabled==code[3])
    else $fatal(1,"Drive B code %0d: disabled %b 40 %b",code,floppy_b_disabled,floppy_b_40);
   checks++;
   drive_b=~drive_b;cycles(3);
   assert(floppy_b_disabled==disabled && floppy_b_40==b40)else $fatal(1,"changed outside reset");checks++;
  end
  // Every language setting, with the bits around it at both levels.
  for(int code=0;code<16;code++)begin
   requested=16'({6'(code[3] ? 6'h3f:6'h00),3'(code[2:0]),7'(code[3] ? 7'h7f:7'h00)});
   cpu_reset=1;cycles(1);cpu_reset=0;cycles(1);
   assert(links==3'(7-code[2:0]))else $fatal(1,"language %0d: links %b",code[2:0],links);checks++;
   requested=~requested;cycles(3);
   assert(links==3'(7-code[2:0]))else $fatal(1,"language changed outside reset");checks++;
  end
  // 8087 option: none at start, Yes, No, and no restart from a reset alone.
  assert(restarts==0 && !ndp_fitted)else $fatal(1,"8087 default");checks++;
  ndp_change(1);ndp_change(0);ndp_change(1);
  cpu_reset=1;cycles(3);cpu_reset=0;cycles(3);
  assert(restarts==3 && ndp_fitted)else $fatal(1,"8087 restart without a change");checks++;
  $display("{\"passed\":true,\"checks\":%0d}",checks);
  $finish;
 end
endmodule
