// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// hps_io key, mouse and joystick events -> Amstrad keyboard events, in the
// 48 MHz service clock.
module pc1640_mister_inputs(
 input wire clk,reset,focus,input wire [10:0] ps2_key,input wire [24:0] ps2_mouse,
 /* verilator lint_off UNUSEDSIGNAL */ input wire [31:0] joystick_0,joystick_1, /* verilator lint_on UNUSEDSIGNAL */ // the framework gives 32 bits per joystick; eight are used
 output wire event_valid,input wire event_ready,output wire [6:0] event_code,
 output wire event_pressed,output wire [5:0] joystick,output wire [1:0] mouse_buttons,
 output wire x_step,x_positive,y_step,y_positive,output wire error
);
 wire key_valid,key_ready,key_overflow;wire [7:0] key_data;
 mister_key_stream key_stream(.clk(clk),.reset_n(!reset),.enabled(!focus),.ps2_key(ps2_key),
  .valid(key_valid),.ready(key_ready),.data(key_data),.overflow(key_overflow));
 reg mouse_seen,mouse_overflow,joy_index;reg [1:0] mouse_phase;reg [23:0] packet;
 wire mouse_valid=mouse_phase!=0;
 wire [7:0] mouse_data=mouse_phase==1 ? packet[7:0]:mouse_phase==2 ? packet[15:8]:packet[23:16];
 always @(posedge clk)begin
  if(reset)begin mouse_seen<=ps2_mouse[24];mouse_overflow<=0;joy_index<=0;mouse_phase<=0;packet<=0;end
  else begin
   joy_index<=!joy_index;
   if(mouse_phase!=0)mouse_phase<=mouse_phase==3 ? 0:mouse_phase+1'b1;
   if(ps2_mouse[24]!=mouse_seen)begin
    mouse_seen<=ps2_mouse[24];
    if(!focus)begin
     if(mouse_phase!=0)mouse_overflow<=1;
     else begin packet<=ps2_mouse[23:0];mouse_phase<=1;end
    end
   end
   if(focus)mouse_phase<=0;
  end
 end
 assign error=key_overflow || mouse_overflow;
 pc1640_mister_key_events native_inputs(.clk(clk),.reset(reset),.focus(focus),
  .key_valid(key_valid),.key_ready(key_ready),.key_data(key_data),
  .joy_valid(1'b1),.joy_index(joy_index),.joy_data(joy_index ? joystick_1[7:0]:joystick_0[7:0]),
  .mouse_valid(mouse_valid),.mouse_index(mouse_phase-2'd1),.mouse_data(mouse_data),
  .event_valid(event_valid),.event_ready(event_ready),.event_code(event_code),.event_pressed(event_pressed),
  .joystick(joystick),.mouse_buttons(mouse_buttons),.x_step(x_step),.x_positive(x_positive),.y_step(y_step),.y_positive(y_positive));
endmodule
