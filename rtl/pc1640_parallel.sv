// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// PC1640 printer port. All pin timing is software controlled.
// No printer, FIFO, PS/2 data direction, EPP/ECP or PIC is implemented here.
module pc1640_parallel(
 input wire clk,bus_reset,system_reset,
 input wire valid,output wire ready,input wire write,input wire [1:0] address,input wire [7:0] wdata,
 output reg rsp_valid,input wire rsp_ready,output reg [7:0] rdata,output reg error,
 input wire busy,ack_n,paper_out,selected,error_n,
 input wire [3:0] control_asserted,input wire [2:0] link_value,
 /* verilator lint_off UNUSEDSIGNAL */ input wire observed_read,observed_implemented,input wire [15:0] observed_address, /* verilator lint_on UNUSEDSIGNAL */ // only the address bits that select the port are decoded
 /* verilator lint_off UNUSEDSIGNAL */ input wire [9:0] switches_on, /* verilator lint_on UNUSEDSIGNAL */ // the port reads back only some of the option switches
 output reg [7:0] data=0,output wire strobe_n,autofeed_n,init_n,select_n,irq7,
 output reg [31:0] operations,output wire [4:0] control_probe
);
 reg [4:0] control;
 reg opt;
 always @(posedge clk)begin
  if(bus_reset)opt<=0;
  else if(observed_read)begin
   if(observed_address[7] && observed_implemented)opt<=0;
   else if(!observed_address[7] && !observed_implemented)opt<=observed_address[14] ? switches_on[9]:switches_on[8];
  end
 end
 // Static links are already the software-visible complement of fitted LK1..3.
 // External control_asserted is in register-bit polarity, not cable voltage.
 reg [8:0] pin_meta,pin_sync;
 always @(posedge clk)begin
  if(bus_reset)begin pin_meta<=9'b010010000;pin_sync<=9'b010010000;end
  else begin pin_meta<={busy,ack_n,paper_out,selected,error_n,control_asserted};pin_sync<=pin_meta;end
 end
 assign strobe_n=!control[0];assign autofeed_n=!control[1];
 assign init_n=control[2];assign select_n=!control[3];
 assign irq7=control[4] && !pin_sync[7];
 assign control_probe=control;
 assign ready=!rsp_valid && !bus_reset && !system_reset;
 wire accept=valid && ready;
 always @(posedge clk)begin
  // TR1.10.2: /RESET true (bit 2 = 1), other controls false. The data latch
  // is undefined after reset on the real machine; here it keeps its value.
  if(bus_reset || system_reset)control<=5'h04;
  if(bus_reset)begin rsp_valid<=0;rdata<=0;error<=0;operations<=0;end
  else begin
   // A warm reset must drain an already accepted reply, including a status snapshot.
   if(rsp_valid && rsp_ready)rsp_valid<=0;
   if(accept)begin
    rsp_valid<=1;rdata<=0;error<=0;operations<=operations+1'b1;
    if(write)case(address)
     0:data<=wdata;
     1:begin end // Read-only status: writes have no implemented effect.
     2:control<=wdata[4:0];
     default:error<=1;
    endcase
    else case(address)
     0:rdata<=data;
     1:rdata<={!pin_sync[8],pin_sync[7:4],link_value};
     // Bits 7-6 read option switches 7-6, bit 5 the switch bit selected
     // by the last unclaimed I/O read (opt).
     2:rdata<={switches_on[6:5],opt,control[4],(control[3:0] | pin_sync[3:0])};
     default:begin rdata<=8'hff;error<=1;end
    endcase
   end
  end
 end
endmodule
