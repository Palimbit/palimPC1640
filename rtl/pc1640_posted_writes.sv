// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Two-entry queue of CPU writes to RAM, counting the one the memory has
// accepted. Inhibit blocks new captures; accepted writes still drain during
// warm abort.
module pc1640_posted_writes(
 input wire clk,cold_reset,inhibit,
 input wire req_valid,output wire req_ready,input wire [22:0] req_address,
 input wire [31:0] req_data,input wire [3:0] req_be,
 output wire m_valid,input wire m_ready,output wire [22:0] m_address,
 output wire [31:0] m_data,output wire [3:0] m_be,
 input wire m_rsp_valid,output wire m_rsp_ready,output wire empty,
 output wire [1:0] occupancy
);
 reg [58:0] slots[0:1];reg head,tail,inflight;reg [1:0] count;
 wire pop=inflight && m_rsp_valid && !cold_reset;
 wire push=req_valid && req_ready;
 assign req_ready=!cold_reset && !inhibit && (count<2 || pop);
 assign m_valid=count!=0 && !inflight && !cold_reset;
 assign {m_address,m_data,m_be}=slots[head];
 assign m_rsp_ready=inflight && !cold_reset;
 assign empty=count==0;assign occupancy=count;
 always @(posedge clk)begin
  if(cold_reset)begin head<=0;tail<=0;count<=0;inflight<=0;end
  else begin
   if(push)begin slots[tail]<={req_address,req_data,req_be};tail<=!tail;end
   if(m_valid && m_ready)inflight<=1;
   if(pop)begin head<=!head;inflight<=0;end
   case({push,pop})2'b10:count<=count+1'b1;2'b01:count<=count-1'b1;default:begin end endcase
  end
 end
`ifndef SYNTHESIS
 always @(posedge clk)if(!cold_reset)begin
  if(count>2)$fatal(1,"posted write overflow");
  if(inflight && count==0)$fatal(1,"posted write lost accepted transaction");
 end
`endif
endmodule
