// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// Order between the clients of the SDRAM controller, as each board builds it:
// MEMORY96=1 for the SiDi, 0 for MiSTer. The graphics adapter writes video
// memory through client 1 and reads it back through client 2 (the scan port,
// which also refills its font cache). A read has to return every byte of the
// writes accepted before it. Client 0 and the frame converter add traffic.
module pc1640_memory_order_tb #(parameter bit MEMORY96=1);
 reg clk=0,memory_clk=0;
 initial forever begin
  memory_clk=1;clk=1;#5.208;memory_clk=0;#5.208;memory_clk=1;clk=0;#5.208;memory_clk=0;#5.208;
 end
 reg cold_reset=1;
 reg [2:0] req_valid=0;wire [2:0] req_ready;reg [2:0] req_write=3'b011;
 reg [22:0] address0=0,address1=0,address2=0;reg [31:0] wdata0=0,wdata1=0;reg [3:0] mask0=15,mask1=15;
 wire [2:0] rsp_valid;reg [2:0] rsp_ready=0;wire [95:0] rsp_rdata;
 reg out_valid=0;wire out_ready,out_data_valid,out_done,initialized;wire [31:0] out_data;
 wire [12:0] sd_address;wire [1:0] sd_bank,sd_dqm;wire sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,dq_oe;wire [15:0] dq_o,dq_i;
 pc1640_sdram_output_bus #(.MEMORY96(MEMORY96)) dut(.clk(clk),.memory_clk(memory_clk),.cold_reset(cold_reset),
  .req_valid(req_valid),.req_ready(req_ready),.req_write(req_write),.req_address({address2,address1,address0}),
  .req_wdata({32'b0,wdata1,wdata0}),.req_byte_enable({4'hf,mask1,mask0}),.rsp_valid(rsp_valid),.rsp_ready(rsp_ready),.rsp_rdata(rsp_rdata),
  .cap_valid(1'b0),.cap_urgent(1'b0),.cap_ready(),.cap_address(23'b0),.cap_words(4'd1),.cap_data(32'b0),.cap_mask(4'b0),.cap_take(),.cap_done(),
  .out_valid(out_valid),.out_ready(out_ready),.out_address(23'h200000),.out_words(4'd8),.out_data_valid(out_data_valid),.out_done(out_done),.out_data(out_data),
  .initialized(initialized),.sd_address(sd_address),.sd_bank(sd_bank),.sd_cs_n(sd_cs_n),.sd_ras_n(sd_ras_n),.sd_cas_n(sd_cas_n),.sd_we_n(sd_we_n),
  .sd_cke(sd_cke),.sd_dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
 pc1640_sdram_stream_model #(.CLOCK_MHZ(MEMORY96 ? 96:48)) ram(.clk(MEMORY96 ? memory_clk:clk),.reset(cold_reset),.a(sd_address),.ba(sd_bank),
  .cs_n(sd_cs_n),.ras_n(sd_ras_n),.cas_n(sd_cas_n),.we_n(sd_we_n),.cke(sd_cke),.dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i),
  .refreshes(),.reads(),.writes(),.max_refresh_gap());
 // Four words of video memory, two of them in another SDRAM row.
 reg [31:0] expected[0:3];reg [31:0] wanted=0;
 int writes=0,reads=0,adjacent=0,since_write=1000;reg [1:0] last_written=0;reg [1:0] w=0,r=0;
 function automatic [22:0] place(input [1:0] n);place=23'h080000+{13'b0,n[1],7'b0,1'b0,n[0]};endfunction
 always @(posedge clk)if(!cold_reset && initialized)begin
  rsp_ready<=3'($urandom);since_write<=since_write+1;
  if(req_valid[0] && req_ready[0])req_valid[0]<=0;
  else if(!req_valid[0] && !rsp_valid[0] && $urandom%4==0)begin
   req_valid[0]<=1;req_write[0]<=1'($urandom);address0<=23'($urandom%4096);wdata0<=$urandom;
  end
  if(out_valid && out_ready)out_valid<=0;else if(!out_valid && $urandom%64==0)out_valid<=1;
  if(req_valid[1] && req_ready[1])begin
   for(int b=0;b<4;b++)if(mask1[b])expected[w][b*8+:8]<=wdata1[b*8+:8];
   req_valid[1]<=0;writes<=writes+1;last_written<=w;since_write<=0;
  end else if(!req_valid[1] && !rsp_valid[1] && writes>=4 && $urandom%3==0)begin
   w=2'($urandom);req_valid[1]<=1;address1<=place(w);wdata1<=$urandom;mask1<=4'($urandom);
  end else if(!req_valid[1] && !rsp_valid[1] && writes<4)begin
   w=2'(writes);req_valid[1]<=1;address1<=place(w);wdata1<=$urandom;mask1<=15;
  end
  if(req_valid[2] && req_ready[2])begin
   req_valid[2]<=0;wanted<=expected[r];
   // A single service clock can accept only one client, so expected holds
   // every write accepted before this read.
   assert(!(req_valid[1] && req_ready[1]))else $fatal(1,"two clients accepted at once");
   if(last_written==r && since_write<16)adjacent<=adjacent+1;
  end else if(!req_valid[2] && !rsp_valid[2] && writes>=4 && $urandom%3==0)begin
   r=$urandom%2==0 ? w:2'($urandom);req_valid[2]<=1;address2<=place(r);
  end
  if(rsp_valid[2] && rsp_ready[2])begin
   assert(rsp_rdata[64+:32]==wanted)else $fatal(1,"scan read %h, accepted writes give %h",rsp_rdata[64+:32],wanted);
   reads<=reads+1;
  end
  if(reads==4000)begin
   assert(adjacent>=200)else $fatal(1,"only %0d reads right after a write of the same word",adjacent);
   $display("{\"passed\":true,\"writes\":%0d,\"reads\":%0d,\"reads_after_write\":%0d}",writes,reads,adjacent);$finish;
  end
 end
 initial begin repeat(8)@(negedge clk);cold_reset=0;end
 initial begin #20000000;$fatal(1,"watchdog");end
endmodule
