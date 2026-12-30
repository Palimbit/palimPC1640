// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// Host keyboard (scan set 2) to Amstrad key events, for the input module of
// each board: MiSTer (pc1640_mister_key_events) or, with SIDI=1, the SiDi
// (pc1640_mist_inputs). Both host Ctrl keys act on the one Ctrl of the
// Amstrad keyboard, and both host Alt keys on its one Alt: the key is
// pressed with the first of the two and released with the last. Opening the
// menu releases every held key, and forgets which host keys held it.
module pc1640_key_events_tb #(parameter bit SIDI=0);
 reg clk=0;always #10 clk=~clk;
 reg reset=1,focus=0,key_valid=0;reg [7:0] key_data=0;wire key_ready;
 wire event_valid,event_pressed;wire [6:0] event_code;reg event_ready=1;
 generate if(SIDI)begin:sidi
  pc1640_mist_inputs dut(.clk(clk),.reset(reset),.focus(focus),.key_valid(key_valid),.key_data(key_data),.key_ready(key_ready),.queue_overflow(),
   .joy_valid(1'b0),.joy_index(1'b0),.joy_data(8'b0),.mouse_valid(1'b0),.mouse_index(2'b0),.mouse_data(8'b0),
   .event_valid(event_valid),.event_ready(event_ready),.event_code(event_code),.event_pressed(event_pressed),
   .joystick(),.mouse_buttons(),.x_step(),.x_positive(),.y_step(),.y_positive());
 end else begin:mister
  pc1640_mister_key_events dut(.clk(clk),.reset(reset),.focus(focus),.key_valid(key_valid),.key_data(key_data),.key_ready(key_ready),
   .joy_valid(1'b0),.joy_index(1'b0),.joy_data(8'b0),.mouse_valid(1'b0),.mouse_index(2'b0),.mouse_data(8'b0),
   .event_valid(event_valid),.event_ready(event_ready),.event_code(event_code),.event_pressed(event_pressed),
   .joystick(),.mouse_buttons(),.x_step(),.x_positive(),.y_step(),.y_positive());
 end endgenerate
 int checks=0,events=0;reg [127:0] down=0;
 always @(posedge clk)if(!reset && event_valid && event_ready)begin
  events<=events+1;down[event_code]<=event_pressed;
  assert(down[event_code]!=event_pressed)else $fatal(1,"key %h repeated state %b",event_code,event_pressed);
 end
 task automatic send(input logic [7:0] value);
  @(negedge clk);while(!key_ready)@(negedge clk);
  key_data=value;key_valid=1;@(negedge clk);key_valid=0;
 endtask
 task automatic host(input logic extended,input logic [7:0] scan,input logic pressed);
  if(extended)send(8'he0);
  if(!pressed)send(8'hf0);
  send(scan);repeat(24)@(negedge clk);
 endtask
 // The state of the key and the number of events since the last call.
 int seen=0;
 task automatic expect_key(input logic [6:0] code,input logic state,input int count,input string why);
  assert(down[code]==state && events-seen==count)
   else $fatal(1,"%s: key %h down=%b (expected %b), %0d events (expected %0d)",why,code,down[code],state,events-seen,count);
  seen=events;checks++;
 endtask
 task automatic menu(input int cycles);
  @(negedge clk);focus=1;repeat(cycles)@(negedge clk);focus=0;repeat(8)@(negedge clk);
 endtask
 task automatic pair(input logic [7:0] scan,input logic [6:0] code);
  for(int first=0;first<2;first++)for(int last=0;last<2;last++)begin
   host(1'(first),scan,1);expect_key(code,1,1,"first of two pressed");
   host(1'(first),scan,1);expect_key(code,1,0,"host typematic repeat");
   host(!1'(first),scan,1);expect_key(code,1,0,"second of two pressed");
   host(!1'(last),scan,0);expect_key(code,1,0,"one of two released");
   host(1'(last),scan,0);expect_key(code,0,1,"last of two released");
  end
  // Menu opened with both held: one release; the late host releases are
  // silent, and the next press of a single key works alone.
  host(0,scan,1);host(1,scan,1);expect_key(code,1,1,"both pressed before the menu");
  menu(400);expect_key(code,0,1,"menu releases the key");
  host(0,scan,0);host(1,scan,0);expect_key(code,0,0,"late host releases");
  host(1,scan,1);expect_key(code,1,1,"single press after the menu");
  host(1,scan,0);expect_key(code,0,1,"single release after the menu");
  // Released while the menu is open: the host byte goes to the menu.
  host(0,scan,1);expect_key(code,1,1,"pressed before the menu");
  @(negedge clk);focus=1;repeat(300)@(negedge clk);host(0,scan,0);focus=0;
  host(1,scan,1);expect_key(code,1,2,"other key after the menu");
  host(1,scan,0);expect_key(code,0,1,"other key released alone");
 endtask
 initial begin
  repeat(4)@(negedge clk);reset=0;repeat(4)@(negedge clk);
  pair(8'h14,7'h1d);
  pair(8'h11,7'h38);
  // Ctrl and Alt do not mix, and other keys are not affected.
  host(1,8'h14,1);host(0,8'h11,1);expect_key(7'h1d,1,2,"right Ctrl and left Alt");
  host(0,8'h11,0);expect_key(7'h1d,1,1,"Ctrl stays with Alt released");
  host(1,8'h14,0);expect_key(7'h1d,0,1,"right Ctrl released");
  host(0,8'h1c,1);expect_key(7'h1e,1,1,"A pressed");
  host(0,8'h1c,0);expect_key(7'h1e,0,1,"A released");
  assert(down==0)else $fatal(1,"keys left down");checks++;
  $display("{\"passed\":true,\"checks\":%0d}",checks);$finish;
 end
 initial begin #20000000;$fatal(1,"watchdog");end
endmodule
