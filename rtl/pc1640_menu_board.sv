// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// PC1640 physical options, applied only while the CPU is in reset.
// Language LK1..3 and IGA SW1..4/6..9: Amstrad TR1.10.3 and 1.22.
module pc1640_menu_board(
 /* verilator lint_off UNUSEDSIGNAL */ input wire clk,reset,cpu_reset,input wire [15:0] requested, /* verilator lint_on UNUSEDSIGNAL */ // bits 14, 6, 4:3 and 1:0 are options of other modules or unused
 // Drive B, in menu order: 0 720K, 1 360K, 2 or 3 no drive B.
 input wire [1:0] drive_b,
 output wire hd_enabled,floppy_b_disabled,floppy_b_40,ems_enabled,video_fast,output wire [2:0] links,
 output reg [9:0] switches_on,output wire [15:0] applied
);
 reg [13:5] board;reg ems,fast_video,b_40;
 assign applied={ems,1'b0,board,2'b0,fast_video,2'b0};
 assign ems_enabled=ems;assign video_fast=fast_video;
 always @(posedge clk)begin
  if(reset)begin board<=0;ems<=0;fast_video<=0;b_40<=0;end
  else if(cpu_reset)begin board<={requested[13:7],drive_b[1],requested[5]};ems<=requested[15];fast_video<=requested[2];b_40<=drive_b==2'd1;end
 end
 // Drive B: an 80-cylinder 720K drive, a 40-cylinder 360K drive, or none.
 assign hd_enabled=board[5];assign floppy_b_disabled=board[6];assign floppy_b_40=b_40;
 // ROS 3.1 indexes its FC00:3EAA language table by the raw bits read at
 // 0379h. Menu English..Italian maps to raw 7..1; raw 0 selects diagnostics.
 assign links=~board[9:7];
 always @*begin
  case(board[13:12])
   0:switches_on=10'h086; // ECD350,80columns
   1:switches_on=10'h087; // ECD200,80columns
   2:switches_on=10'h008; // CD,80columns
   default:switches_on=10'h004; // MD,80columns
  endcase
  case(board[11:10])
   1:switches_on=switches_on|10'h100; // SW9, Danish
   2:switches_on=switches_on|10'h120; // SW9/SW6, Portuguese
   3:switches_on=switches_on|10'h140; // SW9/SW7, Greek
   default:begin end // English with foreign-ROM window disabled
  endcase
 end
endmodule
