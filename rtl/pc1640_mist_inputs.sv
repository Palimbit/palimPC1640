// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// ARM keyboard (scan set 2), mouse and joysticks -> Amstrad keyboard events.
// Keyboard MCU timing and typematic repeat are in the keyboard component.
module pc1640_mist_inputs(
 input wire clk,reset,focus,
 input wire key_valid,input wire [7:0] key_data,output wire key_ready,output reg queue_overflow,
 /* verilator lint_off UNUSEDSIGNAL */ input wire joy_valid,joy_index,input wire [7:0] joy_data, /* verilator lint_on UNUSEDSIGNAL */ // six of the eight joystick bits are used
 input wire mouse_valid,input wire [1:0] mouse_index,input wire [7:0] mouse_data,
 output reg event_valid,input wire event_ready,output reg [6:0] event_code,output reg event_pressed,
 output wire [5:0] joystick,output reg [1:0] mouse_buttons,
 output wire x_step,x_positive,y_step,y_positive
);
 reg extended,released,old_focus,sweeping;reg [6:0] sweep;
 // Only the translated native keys can become held. Keep the sparse holes
 // hard zero instead of synthesising a resettable 128-way write decoder.
 reg [83:1] held_keys;reg held_delete,held_enter;
 wire [127:0] held={11'b0,held_enter,3'b0,held_delete,28'b0,held_keys,1'b0};
 always @(posedge clk)begin
  if(reset)begin held_keys<=0;held_delete<=0;held_enter<=0;end
  else if(event_valid && event_ready)begin
   if(event_code>=1 && event_code<=83)held_keys[event_code]<=event_pressed;
   if(event_code==112)held_delete<=event_pressed;
   if(event_code==116)held_enter<=event_pressed;
  end
 end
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
 // ARM cannot wait for the guest's keyboard ACK. Buffer only keyboard bytes,
 // so a stopped guest never holds status/OSD/disk frames at the shared SPI head.
 (* ramstyle="M9K,no_rw_check" *) reg [7:0] key_fifo[0:31];
 reg [4:0] key_rd,key_wr;reg [5:0] key_count;
 reg [7:0] queued_key;reg queued_valid,key_read_pending,recovering;
 wire key_full=key_count==32;
 wire key_overflow_event=key_valid && !reset && !focus && !recovering && key_full;
 wire key_push=key_valid && !reset && !focus && !recovering && !key_full;
 wire key_pop=key_count!=0 && !queued_valid && !key_read_pending && !reset && !focus && !recovering;
 wire translate_ready=!event_valid && !sweeping;
 wire key_consume=queued_valid && translate_ready && !focus && !recovering;
 always @(posedge clk)begin
  if(key_push)key_fifo[key_wr]<=key_data;
  if(key_pop)queued_key<=key_fifo[key_rd];
 end
 always @(posedge clk)begin
  if(reset)begin
   key_rd<=0;key_wr<=0;key_count<=0;queued_valid<=0;key_read_pending<=0;
   recovering<=0;queue_overflow<=0;
  end else if(focus || key_overflow_event)begin
   key_rd<=0;key_wr<=0;key_count<=0;queued_valid<=0;key_read_pending<=0;
   if(focus)recovering<=0;
   else begin recovering<=1;queue_overflow<=1;end
  end else begin
   case({key_push,key_pop})
    2'b10:key_count<=key_count+1'b1;2'b01:key_count<=key_count-1'b1;
    default:begin end
   endcase
   if(key_push)key_wr<=key_wr+1'b1;
   if(key_pop)begin key_rd<=key_rd+1'b1;key_read_pending<=1;end
   if(key_read_pending)begin key_read_pending<=0;queued_valid<=1;end
   if(key_consume)queued_valid<=0;
  end
 end
 // The FIFO already has a read-pending cycle before queued_valid. Use that
 // existing cycle for a synchronous translation ROM: no extra event latency.
 (* ramstyle="M9K" *) reg [6:0] keymap[0:511];reg [6:0] code;
 initial for(integer k=0;k<512;k=k+1)keymap[k]=translate(8'(k),k>=256);
 always @(posedge clk)code<=keymap[{extended,queued_key}];
 // Modern left/right Ctrl and Alt share one physical Amstrad key. Its
 // release must wait until both host keys are up.
 wire native_pressed=queued_key==8'h14 ? (!released || ctrl_sources[!extended]):
                     queued_key==8'h11 ? (!released || alt_sources[!extended]):!released;
 assign joystick=joy0|joy1;
 assign key_ready=1'b1;
 assign x_step=dx!=0 && !focus;assign x_positive=!dx[9];
 assign y_step=dy!=0 && !focus;assign y_positive=!dy[9]; // PS/2 up is positive.
 always @(posedge clk)begin
  if(reset)begin
   extended<=0;released<=0;old_focus<=0;sweeping<=0;sweep<=0;ctrl_sources<=0;alt_sources<=0;
   event_valid<=0;event_code<=0;event_pressed<=0;joy0<=0;joy1<=0;mouse_buttons<=0;mouse_flags<=0;mouse_dx<=0;dx<=0;dy<=0;pause_left<=0;
  end else begin
   old_focus<=focus;
   if(event_valid && event_ready)event_valid<=0;
   if(dx!=0)dx<=dx+(dx[9] ? 10'd1:10'h3ff);
   if(dy!=0)dy<=dy+(dy[9] ? 10'd1:10'h3ff);
   if(sweeping && !event_valid)begin
    if(held[sweep])begin event_valid<=1;event_code<=sweep;event_pressed<=0;end
    if(sweep==127)sweeping<=0;else sweep<=sweep+1'b1;
   end
   if(key_consume)begin
    if(focus)begin extended<=0;released<=0;pause_left<=0;end
    else if(pause_left!=0)pause_left<=pause_left-1'b1;
    else if(queued_key==8'he1)begin pause_left<=7;extended<=0;released<=0;end
    else if(queued_key==8'he0)extended<=1;
    else if(queued_key==8'hf0)released<=1;
    else begin
     extended<=0;released<=0;
     if(queued_key==8'h14)ctrl_sources[extended]<=!released;
     if(queued_key==8'h11)alt_sources[extended]<=!released;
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
   // On local input overflow release held guest keys when ACK resumes. Keep
   // draining SPI; opening OSD explicitly re-arms input after this fault.
   if((focus && !old_focus) || key_overflow_event)begin sweeping<=1;sweep<=0;extended<=0;released<=0;pause_left<=0;ctrl_sources<=0;alt_sources<=0;end
  end
 end
endmodule
