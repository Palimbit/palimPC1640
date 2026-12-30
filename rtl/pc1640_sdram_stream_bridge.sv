// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Related clocks from one PLL: 48 MHz service, 96 MHz memory. Held request
// and response bundles with toggles, not an asynchronous clock-domain
// crossing; all crossing paths are timed. One operation in flight; write
// streams are gathered in the service clock before launch. Reads return at
// most one word per service clock.
module pc1640_sdram_stream_bridge #(
 parameter integer MEMORY_MHZ=96,INIT_CYCLES=MEMORY_MHZ*200,
 parameter integer REF_INTERVAL=MEMORY_MHZ*7
)(
 input wire clk,memory_clk,cold_reset,request,write,
 input wire [22:0] address,input wire [3:0] words,
 input wire [31:0] wdata,input wire [3:0] byte_enable,
 output wire ready,done,write_take,read_valid,output wire [31:0] rdata,
 output wire initialized,
 output reg [12:0] sd_address,output reg [1:0] sd_bank,
 output reg sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,
 output reg [1:0] sd_dqm,output reg [15:0] dq_o,output reg dq_oe,
 input wire [15:0] dq_i
);
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED" *) reg [1:0] memory_reset_pipe=2'b11;
 always @(posedge memory_clk or posedge cold_reset)
  if(cold_reset)memory_reset_pipe<=2'b11;
  else memory_reset_pipe<={memory_reset_pipe[0],1'b0};
 wire memory_reset=memory_reset_pipe[1];
 reg source_busy,source_initialized,gather;
 reg request_toggle,request_seen,complete_toggle,complete_seen,read_toggle,read_seen;
 reg memory_busy;
 reg op_write;reg [22:0] op_address;reg [3:0] op_words,last_mask;
 reg [127:0] payload;reg [1:0] gather_index,write_index;reg [2:0] gather_left;
 reg [31:0] response_bundle;
 wire engine_ready,engine_done,engine_take,engine_read_valid,engine_initialized;
 wire [31:0] engine_data;
 wire engine_request=!memory_busy && request_toggle!=request_seen && !memory_reset;
 wire [12:0] raw_address;wire [1:0] raw_bank,raw_dqm;
 wire raw_cs_n,raw_ras_n,raw_cas_n,raw_we_n,raw_cke,raw_oe;wire [15:0] raw_data;
 assign ready=source_initialized && !source_busy && !cold_reset;
 assign initialized=source_initialized && !cold_reset;
 assign write_take=!cold_reset && ((ready && request && write) || gather);
 assign done=source_busy && complete_toggle!=complete_seen && !cold_reset;
 assign read_valid=source_busy && read_toggle!=read_seen && !cold_reset;
 assign rdata=response_bundle;
 always @(posedge clk)begin
  if(cold_reset)begin
   source_busy<=0;source_initialized<=0;gather<=0;request_toggle<=0;
   complete_seen<=0;read_seen<=0;op_write<=0;op_address<=0;op_words<=0;
   last_mask<=0;payload<=0;gather_index<=0;gather_left<=0;
  end else begin
   source_initialized<=engine_initialized;
   if(request && ready)begin
    source_busy<=1;op_write<=write;op_address<=address;op_words<=words;last_mask<=byte_enable;
    if(write)payload[31:0]<=wdata;
    if(write && words>1)begin gather<=1;gather_index<=1;gather_left<=3'(words-1'b1);end
    else request_toggle<=!request_toggle;
   end
   if(gather)begin
    payload[gather_index*32+:32]<=wdata;last_mask<=byte_enable;
    gather_index<=gather_index+1'b1;gather_left<=gather_left-1'b1;
    if(gather_left==1)begin gather<=0;request_toggle<=!request_toggle;end
   end
   if(source_busy && read_toggle!=read_seen)read_seen<=read_toggle;
   if(done)begin complete_seen<=complete_toggle;source_busy<=0;end
  end
 end
 always @(posedge memory_clk)begin
  if(memory_reset)begin
   request_seen<=0;memory_busy<=0;complete_toggle<=0;read_toggle<=0;
   response_bundle<=0;write_index<=0;
  end else begin
   if(engine_request && engine_ready)begin request_seen<=request_toggle;memory_busy<=1;end
   if(engine_take)write_index<=write_index+1'b1;
   // Data must be held WITH its toggle. Directly exposing engine_data can
   // overwrite a word before the service edge when the stream changes phase.
   if(engine_read_valid)begin response_bundle<=engine_data;read_toggle<=!read_toggle;end
   if(engine_done && memory_busy)begin
    complete_toggle<=!complete_toggle;memory_busy<=0;write_index<=0;
   end
  end
 end
 pc1640_sdram_stream #(.CLOCK_MHZ(MEMORY_MHZ),.INIT_CYCLES(INIT_CYCLES),
  .REF_INTERVAL(REF_INTERVAL),.READ_CAPTURE_DELAY(1)) engine(
  .clk(memory_clk),.cold_reset(memory_reset),.request(engine_request),.write(op_write),
  .address(op_address),.words(op_words),.wdata(payload[write_index*32+:32]),
  .byte_enable({2'b0,write_index}+4'd1==op_words ? last_mask:4'hf),
  .ready(engine_ready),.done(engine_done),.write_take(engine_take),
  .read_valid(engine_read_valid),.rdata(engine_data),.initialized(engine_initialized),
  .sd_address(raw_address),.sd_bank(raw_bank),.sd_cs_n(raw_cs_n),.sd_ras_n(raw_ras_n),
  .sd_cas_n(raw_cas_n),.sd_we_n(raw_we_n),.sd_cke(raw_cke),.sd_dqm(raw_dqm),
  .dq_o(raw_data),.dq_oe(raw_oe),.dq_i(dq_i));
 // Registered command/data pad stage. DQ is captured by the board PHY on
 // the shifted 96 MHz clock of the same PLL, not on the 48 MHz service clock.
 always @(posedge memory_clk)begin
  if(memory_reset)begin
   sd_address<=0;sd_bank<=0;sd_dqm<=3;sd_cs_n<=1;sd_ras_n<=1;
   sd_cas_n<=1;sd_we_n<=1;sd_cke<=1;dq_o<=0;dq_oe<=0;
  end else begin
   sd_address<=raw_address;sd_bank<=raw_bank;sd_dqm<=raw_dqm;sd_cs_n<=raw_cs_n;
   sd_ras_n<=raw_ras_n;sd_cas_n<=raw_cas_n;sd_we_n<=raw_we_n;sd_cke<=raw_cke;
   dq_o<=raw_data;dq_oe<=raw_oe;
  end
 end
`ifndef SYNTHESIS
 initial if(MEMORY_MHZ!=96)$fatal(1,"stream bridge requires related 48/96 MHz clocks");
 always @(posedge clk)if(!cold_reset && request && ready)begin
  assert(words>=1 && words<=8 && (!write || words<=4))else $fatal(1,"invalid prefetched stream size");
 end
`endif
endmodule
