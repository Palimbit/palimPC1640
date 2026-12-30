// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Scan set 2 bytes, mouse packets and joysticks -> Amstrad keyboard events.
// Keyboard MCU timing and typematic repeat are in the keyboard component.
module pc1640_mister_key_events(
 input wire clk,reset,focus,
 input wire key_valid,input wire [7:0] key_data,output wire key_ready,
 /* verilator lint_off UNUSEDSIGNAL */ input wire joy_valid,joy_index,input wire [7:0] joy_data, /* verilator lint_on UNUSEDSIGNAL */ // six of the eight joystick bits are used
 input wire mouse_valid,input wire [1:0] mouse_index,input wire [7:0] mouse_data,
 output reg event_valid,input wire event_ready,output reg [6:0] event_code,output reg event_pressed,
 output wire [5:0] joystick,output reg [1:0] mouse_buttons,
 output wire x_step,x_positive,y_step,y_positive
);
 reg extended,released,old_focus,sweeping;reg [6:0] sweep;
 reg [127:0] held;
 reg [1:0] ctrl_sources,alt_sources;
 reg [2:0] pause_left;reg [5:0] joy0,joy1;
 /* verilator lint_off UNUSEDSIGNAL */ reg [7:0] mouse_flags,mouse_dx; /* verilator lint_on UNUSEDSIGNAL */ // two flag bits of the mouse packet are not needed
 reg signed [9:0] dx,dy;
 function automatic [6:0] translate(input [7:0] s,input e);
  begin
   translate=0;
   if(e)case(s)
    8'h71:translate=7'h70;8'h5a:translate=7'h74;
    8'h14:translate=7'h1d;8'h11:translate=7'h38;8'h4a:translate=7'h35;
    8'h6c:translate=7'h47;8'h75:translate=7'h48;8'h7d:translate=7'h49;
    8'h6b:translate=7'h4b;8'h74:translate=7'h4d;8'h69:translate=7'h4f;
    8'h72:translate=7'h50;8'h7a:translate=7'h51;8'h70:translate=7'h52;
    default:translate=0;
   endcase
   else case(s)
    8'h76:translate=1;
    8'h16:translate=2;8'h1e:translate=3;8'h26:translate=4;8'h25:translate=5;8'h2e:translate=6;
    8'h36:translate=7;8'h3d:translate=8;8'h3e:translate=9;8'h46:translate=10;8'h45:translate=11;
    8'h4e:translate=12;8'h55:translate=13;8'h66:translate=14;8'h0d:translate=15;
    8'h15:translate=16;8'h1d:translate=17;8'h24:translate=18;8'h2d:translate=19;8'h2c:translate=20;
    8'h35:translate=21;8'h3c:translate=22;8'h43:translate=23;8'h44:translate=24;8'h4d:translate=25;
    8'h54:translate=26;8'h5b:translate=27;8'h5a:translate=28;8'h14:translate=29;
    8'h1c:translate=30;8'h1b:translate=31;8'h23:translate=32;8'h2b:translate=33;8'h34:translate=34;
    8'h33:translate=35;8'h3b:translate=36;8'h42:translate=37;8'h4b:translate=38;8'h4c:translate=39;
    8'h52:translate=40;8'h0e:translate=41;8'h12:translate=42;8'h5d:translate=43;
    8'h1a:translate=44;8'h22:translate=45;8'h21:translate=46;8'h2a:translate=47;8'h32:translate=48;
    8'h31:translate=49;8'h3a:translate=50;8'h41:translate=51;8'h49:translate=52;8'h4a:translate=53;
    8'h59:translate=54;8'h7c:translate=55;8'h11:translate=56;8'h29:translate=57;8'h58:translate=58;
    8'h05:translate=59;8'h06:translate=60;8'h04:translate=61;8'h0c:translate=62;8'h03:translate=63;
    8'h0b:translate=64;8'h83:translate=65;8'h0a:translate=66;8'h01:translate=67;8'h09:translate=68;
    8'h77:translate=69;8'h7e:translate=70;8'h6c:translate=71;8'h75:translate=72;8'h7d:translate=73;
    8'h7b:translate=74;8'h6b:translate=75;8'h73:translate=76;8'h74:translate=77;8'h79:translate=78;
    8'h69:translate=79;8'h72:translate=80;8'h7a:translate=81;8'h70:translate=82;8'h71:translate=83;
    default:translate=0; // F11/F12/Windows/Pause have no invented Amstrad key.
   endcase
  end
 endfunction
 wire [6:0] code=translate(key_data,extended);
 // Modern left/right Ctrl and Alt share one physical Amstrad key. Its
 // release must wait until both host keys are up.
 wire native_pressed=key_data==8'h14 ? (!released || ctrl_sources[!extended]):
                     key_data==8'h11 ? (!released || alt_sources[!extended]):!released;
 assign joystick=joy0|joy1;
 assign key_ready=!event_valid && !sweeping;
 assign x_step=dx!=0 && !focus;assign x_positive=!dx[9];
 assign y_step=dy!=0 && !focus;assign y_positive=!dy[9]; // PS/2 up is positive.
 always @(posedge clk)begin
  if(reset)begin
   extended<=0;released<=0;old_focus<=0;sweeping<=0;sweep<=0;held<=0;ctrl_sources<=0;alt_sources<=0;
   event_valid<=0;event_code<=0;event_pressed<=0;joy0<=0;joy1<=0;mouse_buttons<=0;mouse_flags<=0;mouse_dx<=0;dx<=0;dy<=0;pause_left<=0;
  end else begin
   old_focus<=focus;
   if(event_valid && event_ready)begin event_valid<=0;held[event_code]<=event_pressed;end
   if(dx>0)dx<=dx-1'b1;else if(dx<0)dx<=dx+1'b1;
   if(dy>0)dy<=dy-1'b1;else if(dy<0)dy<=dy+1'b1;
   if(sweeping && !event_valid)begin
    if(held[sweep])begin event_valid<=1;event_code<=sweep;event_pressed<=0;end
    if(sweep==127)sweeping<=0;else sweep<=sweep+1'b1;
   end
   if(key_valid && key_ready)begin
    if(focus)begin extended<=0;released<=0;pause_left<=0;end
    else if(pause_left!=0)pause_left<=pause_left-1'b1;
    else if(key_data==8'he1)begin pause_left<=7;extended<=0;released<=0;end
    else if(key_data==8'he0)extended<=1;
    else if(key_data==8'hf0)released<=1;
    else begin
     extended<=0;released<=0;
     if(key_data==8'h14)ctrl_sources[extended]<=!released;
     if(key_data==8'h11)alt_sources[extended]<=!released;
     if(code!=0 && held[code]!=native_pressed)begin event_valid<=1;event_code<=code;event_pressed<=native_pressed;end
    end
   end
   if(joy_valid && !focus)begin
    if(joy_index)joy1<={joy_data[5:4],joy_data[0],joy_data[1],joy_data[2],joy_data[3]};
    else joy0<={joy_data[5:4],joy_data[0],joy_data[1],joy_data[2],joy_data[3]};
   end
   if(mouse_valid && !focus)case(mouse_index)
    0:mouse_flags<=mouse_data;
    1:mouse_dx<=mouse_data;
    2:begin
     mouse_buttons<=mouse_flags[1:0];
     dx<=mouse_flags[6] ? (mouse_flags[4] ? -10'sd255:10'sd255):$signed({mouse_flags[4],mouse_flags[4],mouse_dx});
     dy<=mouse_flags[7] ? (mouse_flags[5] ? -10'sd255:10'sd255):$signed({mouse_flags[5],mouse_flags[5],mouse_data});
    end
    default:begin end
   endcase
   if(focus)begin joy0<=0;joy1<=0;mouse_buttons<=0;dx<=0;dy<=0;end
   if(focus && !old_focus)begin sweeping<=1;sweep<=0;extended<=0;released<=0;pause_left<=0;ctrl_sources<=0;alt_sources<=0;end
  end
 end
endmodule
