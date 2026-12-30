// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Startup and status picture, 640x400 at 60 Hz: 48 MHz service clock,
// 24 MHz pixels.
module pc1640_mister_startup(
 /* verilator lint_off UNUSEDSIGNAL */ input wire clk,reset,ready,input wire [4:0] errors,input wire [15:0] progress, /* verilator lint_on UNUSEDSIGNAL */ // the bar shows the upper bits of the count
 output reg ce,hs,vs,de,output reg [7:0] red,green,blue,
 // Position of the pixel shown, for the frame converter.
 output reg [9:0] pixel_x,output reg [8:0] pixel_y
);
 reg phase;reg [9:0] x;reg [8:0] y;
 function automatic [34:0] font(input [7:0] c);
  case(c)
   "A":font=35'b01110_10001_10001_11111_10001_10001_10001;
   "C":font=35'b01111_10000_10000_10000_10000_10000_01111;
   "D":font=35'b11110_10001_10001_10001_10001_10001_11110;
   "E":font=35'b11111_10000_10000_11110_10000_10000_11111;
   "F":font=35'b11111_10000_10000_11110_10000_10000_10000;
   "L":font=35'b10000_10000_10000_10000_10000_10000_11111;
   "M":font=35'b10001_11011_10101_10101_10001_10001_10001;
   "N":font=35'b10001_11001_11001_10101_10011_10011_10001;
   "O":font=35'b01110_10001_10001_10001_10001_10001_01110;
   "P":font=35'b11110_10001_10001_11110_10000_10000_10000;
   "R":font=35'b11110_10001_10001_11110_10100_10010_10001;
   "S":font=35'b01111_10000_10000_01110_00001_00001_11110;
   "T":font=35'b11111_00100_00100_00100_00100_00100_00100;
   "U":font=35'b10001_10001_10001_10001_10001_10001_01110;
   "Y":font=35'b10001_10001_01010_00100_00100_00100_00100;
   "0":font=35'b01110_10001_10011_10101_11001_10001_01110;
   "1":font=35'b00100_01100_00100_00100_00100_00100_01110;
   "2":font=35'b01110_10001_00001_00010_00100_01000_11111;
   "3":font=35'b11110_00001_00001_01110_00001_00001_11110;
   "4":font=35'b00010_00110_01010_10010_11111_00010_00010;
   "5":font=35'b11111_10000_10000_11110_00001_00001_11110;
   "6":font=35'b01110_10000_10000_11110_10001_10001_01110;
   "7":font=35'b11111_00001_00010_00100_01000_01000_01000;
   "8":font=35'b01110_10001_10001_01110_10001_10001_01110;
   "9":font=35'b01110_10001_10001_01111_00001_00001_01110;
   "B":font=35'b11110_10001_10001_11110_10001_10001_11110;
   ".":font=35'b00000_00000_00000_00000_00000_00110_00110;
   default:font=0;
  endcase
 endfunction
 function automatic [7:0] character(input [1:0] line_number,input [4:0] index);
  reg [127:0] text;
  begin
   case(line_number)
    0:text="AMSTRAD PC1640  ";
    1:text=|errors ? "CORE ERROR      ":ready ? "ROM READY       ":"LOAD PC1640.ROM ";
    2:text="F12 MENU        ";
    default:text="                ";
   endcase
   character=text[127-index*8-:8];
  end
 endfunction
 reg ink;reg [1:0] line_number;reg [34:0] glyph;reg [7:0] ch;
 /* verilator lint_off UNUSEDSIGNAL */ reg [9:0] tx;reg [8:0] ty; /* verilator lint_on UNUSEDSIGNAL */ // only the cell and glyph bits of the offsets are used
 always @*begin
  ink=0;line_number=0;tx=x-64;ty=0;glyph=0;ch=0;
  if(y>=64 && y<92)begin line_number=0;ty=y-64;end
  else if(y>=128 && y<156)begin line_number=1;ty=y-128;end
  else if(y>=192 && y<220)begin line_number=2;ty=y-192;end
  else line_number=3;
  if(line_number!=3 && x>=64 && x<576 && tx[4:2]<5)begin
   ch=character(line_number,tx[9:5]);glyph=font(ch);ink=glyph[34-ty[4:2]*5-32'(tx[4:2])];
  end
 end
 always @(posedge clk)begin
  if(reset)begin phase<=0;x<=0;y<=0;ce<=0;hs<=0;vs<=0;de<=0;red<=0;green<=0;blue<=0;pixel_x<=0;pixel_y<=0;end
  else begin
   phase<=!phase;ce<=phase;
   if(phase)begin
    pixel_x<=x;pixel_y<=y;
    hs<=x>=656 && x<752;vs<=y>=412 && y<416;de<=x<640 && y<400;
    red<=0;green<=0;blue<=0;
    if(x<640 && y<400)begin
     red<=ink ? 8'hff:(|errors ? 8'h40:8'h08);green<=ink ? 8'hff:8'h10;blue<=ink ? 8'hff:8'h30;
     if(y>=260 && y<276 && x>=64 && x<448)begin
      red<=0;green<=32'(x)<64+{23'b0,progress[15:7]} ? 8'hc0:8'h20;blue<=8'h70;
     end
    end
    if(x==799)begin x<=0;y<=y==499 ? 0:y+1'b1;end else x<=x+1'b1;
   end
  end
 end
endmodule
