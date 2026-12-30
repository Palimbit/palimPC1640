// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Changes the video PLL between 54 MHz and 40 MHz when the menu asks for it:
// holds the video side, writes N, M, C and the start register, and waits until
// the PLL has been locked for 1,024 clocks. Nothing is written otherwise.
module pc1640_mister_video_rate(
 input wire clk,reset,vga_request,pll_locked,busy,
 output reg write,output reg [5:0] address,output reg [31:0] data,
 output reg vga,running
);
 // Counter words: low count in 7:0, high count in 15:8, bit 17 for an odd
 // divisor, whose high count is one more. The C word has the counter, 0, in
 // bits 22:18. Bit 16 is a divisor of one. N is always written: the Fitter
 // builds an integer PLL with N=2 and twice the M that the source asks for.
 localparam [5:0] START=6'd2,N=6'd3,M=6'd4,C=6'd5;
 localparam [31:0] N_1=32'h0001_0000,M_27=32'h0002_0e0d,C_25=32'h0002_0d0c,M_24=32'h0000_0c0c,C_30=32'h0000_0f0f;
 reg locked_meta,locked_sync,request_meta,request_sync;
 reg [2:0] state;reg [9:0] count;
 always @(posedge clk)begin
  locked_meta<=pll_locked;locked_sync<=locked_meta;
  request_meta<=vga_request;request_sync<=request_meta;
  if(reset)begin write<=0;address<=0;data<=0;vga<=0;running<=0;state<=6;count<=0;end
  else case(state)
   0:if(request_sync!=vga)begin running<=0;count<=0;state<=1;end
   1:begin count<=count+1'b1;if(&count)begin vga<=request_sync;state<=2;end end
   2:begin write<=1;address<=N;data<=N_1;if(write && !busy)begin write<=0;state<=3;end end
   3:begin write<=1;address<=M;data<=vga ? M_24:M_27;if(write && !busy)begin write<=0;state<=4;end end
   4:begin write<=1;address<=C;data<=vga ? C_30:C_25;if(write && !busy)begin write<=0;state<=5;end end
   5:begin write<=1;address<=START;data<=1;if(write && !busy)begin write<=0;count<=0;state<=6;end end
   // The block holds "busy" while it writes to the PLL.
   default:if(busy || !locked_sync)count<=0;else if(&count)begin running<=1;state<=0;end else count<=count+1'b1;
  endcase
 end
endmodule
