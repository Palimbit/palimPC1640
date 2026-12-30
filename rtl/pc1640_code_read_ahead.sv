// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Code read-ahead: after a code fetch misses the read cache, reads the next
// RAM word into the cache. One word at a time, no extra storage, and never a
// speculative device access.
module pc1640_code_read_ahead(
 input wire clk,cold_reset,abort,ram_640,invalidate,store_event,
 input wire seed_valid,input wire [19:0] seed_address,
 /* verilator lint_off UNUSEDSIGNAL */ input wire code_ale,input wire [19:0] code_address, /* verilator lint_on UNUSEDSIGNAL */ // compared by word: the two low bits are not needed
 input wire d_valid,output wire d_ready,input wire d_write,
 input wire [22:0] d_address,input wire [31:0] d_wdata,input wire [3:0] d_be,
 output wire d_rsp_valid,input wire d_rsp_ready,output wire [31:0] d_rdata,
 output wire m_valid,input wire m_ready,output wire m_write,
 output wire [22:0] m_address,output wire [31:0] m_wdata,output wire [3:0] m_be,
 input wire m_rsp_valid,output wire m_rsp_ready,input wire [31:0] m_rdata,
 output wire fill_valid,output wire [19:0] fill_address,output wire [31:0] fill_data,
 output wire busy
);
 localparam [1:0] IDLE=0,DEMAND=1,REQUEST=2,RESPONSE=3;
 reg [1:0] state;
 reg pending,cancelled;
 /* verilator lint_off UNUSEDSIGNAL */ reg [19:0] source_word,target; /* verilator lint_on UNUSEDSIGNAL */ // compared by word: the two low bits are not needed
 wire branch=code_ale && code_address[19:2]!=source_word[19:2] && code_address[19:2]!=target[19:2];
 wire kill=abort || invalidate || store_event || branch;
 wire [20:0] next_word={1'b0,seed_address[19:2],2'b00}+21'd4;
 wire seed_safe=seed_address<20'h80000 || (ram_640 && seed_address<20'ha0000);
 wire target_safe=next_word<(ram_640 ? 21'ha0000:21'h80000);
 assign m_valid=!cold_reset && ((state==IDLE && d_valid) || (state==REQUEST && !abort));
 assign m_write=state==REQUEST ? 1'b0:d_write;
 assign m_address=state==REQUEST ? {5'b0,target[19:2]}:d_address;
 assign m_wdata=state==REQUEST ? 32'b0:d_wdata;
 assign m_be=state==REQUEST ? 4'b1111:d_be;
 assign d_ready=state==IDLE && !cold_reset && m_ready;
 assign d_rsp_valid=state==DEMAND && m_rsp_valid && !cold_reset;
 assign d_rdata=m_rdata;
 // An accepted speculative transaction always drains, even during warm abort.
 assign m_rsp_ready=!cold_reset && (state==RESPONSE || (state==DEMAND && d_rsp_ready));
 assign fill_valid=state==RESPONSE && m_rsp_valid && !cancelled && !kill && !cold_reset;
 assign fill_address=target;assign fill_data=m_rdata;
 assign busy=state!=IDLE || pending;
 always @(posedge clk)begin
  if(cold_reset)begin state<=IDLE;pending<=0;cancelled<=0;source_word<=0;target<=0;end
  else begin
   if(kill)begin pending<=0;cancelled<=1;end
   case(state)
    IDLE:begin
     // Demand wins before speculation is committed. Once REQUEST is visible,
     // its bundle stays fixed under backpressure; a later demand must wait.
     if(d_valid)begin pending<=0;if(m_ready)state<=DEMAND;end
     else if(pending && !kill)begin state<=REQUEST;pending<=0;cancelled<=0;end
    end
    DEMAND:if(m_rsp_valid && d_rsp_ready)state<=IDLE;
    REQUEST:if(abort)state<=IDLE;else if(m_ready)state<=RESPONSE;
    RESPONSE:if(m_rsp_valid)begin state<=IDLE;cancelled<=0;end
    default:state<=IDLE;
   endcase
   // Seed only accompanies completion of a real code read, never an ahead read.
   if(seed_valid && state==DEMAND && m_rsp_valid && d_rsp_ready && seed_safe && target_safe && !kill)begin
    pending<=1;source_word<={seed_address[19:2],2'b00};target<=next_word[19:0];cancelled<=0;
   end
  end
 end
`ifndef SYNTHESIS
 always @(posedge clk)begin
  if(!cold_reset)begin
   if(state==REQUEST && m_valid && (m_write || m_be!=15 || m_address>=(ram_640 ? 23'h28000:23'h20000)))$fatal(1,"ahead escaped conventional RAM");
   if(seed_valid && !(state==DEMAND && m_rsp_valid && d_rsp_ready))$fatal(1,"ahead seed without demand completion");
  end
 end
`endif
endmodule
