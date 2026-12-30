// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// The 64 palette values of an EGA mode on each kind of monitor: six-wire
// colour (ECD, 350 lines), IRGB (200 lines) and the video and intensity
// wires of the PC-MD. Expected values are written as two-bit levels.
module pc1640_monitor_colour_tb;
 reg [5:0] value;reg irgb,mono;integer failures=0,checks=0;
 function automatic [5:0] level(input primary,secondary);level=(primary?6'd42:6'd0)+(secondary?6'd21:6'd0);endfunction
 // Palette register: bits 5 to 0 are r g/I b/V R G B.
 wire [5:0] red_in=level(value[2],value[5]),green_in=level(value[1],value[4]),blue_in=level(value[0],value[3]);
 wire [5:0] red,green,blue;
 pc1640_monitor_colour dut(.irgb(irgb),.mono(mono),.red_in(red_in),.green_in(green_in),.blue_in(blue_in),.red(red),.green(green),.blue(blue));
 reg [17:0] expected;
 initial begin
  for(int m=0;m<4;m++)for(int v=0;v<64;v++)begin
   {mono,irgb}=2'(m);value=6'(v);#1;
   if(mono)case({value[3],value[4]})
     2'b00:expected={3{6'd0}};2'b01:expected={3{6'd21}};2'b10:expected={3{6'd42}};default:expected={3{6'd63}};
    endcase
   else if(!irgb)expected={red_in,green_in,blue_in};
   else if(value[2:0]==3'b110 && !value[4])expected={6'd42,6'd21,6'd0};
   else expected={level(value[2],value[4]),level(value[1],value[4]),level(value[0],value[4])};
   checks++;
   if({red,green,blue}!=expected)begin failures++;$display("palette %h mono %0d irgb %0d: %0d %0d %0d",value,mono,irgb,red,green,blue);end
  end
  if(failures!=0)$fatal(1,"%0d of %0d monitor colours are wrong",failures,checks);
  $display("PASS %0d monitor colours",checks);$finish;
 end
endmodule
