// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// SDRAM arbiter for the video output path. The three main board clients keep
// their single-word handshakes; frame capture and display add short streamed
// bursts. IGA scan requests take the next grant; the others rotate fairly.
// With SCAN_GUARD the bursts also wait while the IGA is late with its line.
module pc1640_sdram_output_bus #(
 parameter integer CLOCK_MHZ=48,INIT_CYCLES=CLOCK_MHZ*200,REF_INTERVAL=CLOCK_MHZ*7,
 parameter bit MEMORY96=0,PARITY_BANK2=0,FAST_NATIVE_REPLY=1,ROW_BANK_INTERLEAVE=0,SCAN_GUARD=0,
 parameter integer SCAN_PACE=22
)(
 /* verilator lint_off UNUSEDSIGNAL */ input wire clk,memory_clk,cold_reset, /* verilator lint_on UNUSEDSIGNAL */ // memory_clk is used only with MEMORY96
 input wire [2:0] req_valid,output reg [2:0] req_ready,input wire [2:0] req_write,
 input wire [68:0] req_address,input wire [95:0] req_wdata,input wire [11:0] req_byte_enable,
 output wire [2:0] rsp_valid,input wire [2:0] rsp_ready,output wire [95:0] rsp_rdata,
 input wire cap_valid,cap_urgent,output wire cap_ready,input wire [22:0] cap_address,
 input wire [3:0] cap_words,input wire [31:0] cap_data,input wire [3:0] cap_mask,
 output wire cap_take,cap_done,
 input wire out_valid,output wire out_ready,input wire [22:0] out_address,
 input wire [3:0] out_words,output wire out_data_valid,out_done,output wire [31:0] out_data,
 output wire initialized,output wire [12:0] sd_address,output wire [1:0] sd_bank,
 output wire sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,output wire [1:0] sd_dqm,
 output wire [15:0] dq_o,output wire dq_oe,input wire [15:0] dq_i
);
 // The IGA reads one word at a time and asks for the next a few clocks after
 // each reply. A burst that starts in that gap costs about as much as two
 // scan reads, and one after every read makes 80 characters last longer than
 // the 2,197 clocks of the shortest line (744 dots at 16.257 MHz). scan_lead counts how far the scan is ahead of
 // one read every SCAN_PACE clocks (80 reads in 1,760); behind that, bursts
 // stay out of the gap. An urgent capture does not wait. A pause of the scan
 // ends its line. A burst that had to wait goes before the next CPU access,
 // one for one, so that the picture going out does not run short instead.
 // Without bursts the guard changes nothing.
 localparam integer SCAN_GAP=10;
 wire hold_bursts,burst_owed;
 wire cap_ask=cap_valid && (cap_urgent || !hold_bursts);
 wire out_ask=out_valid && !hold_bursts;
 wire burst_first=burst_owed && (cap_ask || out_ask);
 reg [1:0] slot;reg capture_yield;
 wire native_waiting=|(req_valid[1:0] & ~rsp_valid[1:0]);
 // A completion may retire the current CPU read while the engine is busy;
 // the engine accepts its next request only at a later service edge. Only
 // stored responses take part in arbitration: when the engine is ready,
 // native_reply is low, so the accepted transactions are the same, and the
 // memory-clock completion stays out of the request address mux.
 wire grant_native_waiting=|(req_valid[1:0] & ~held_valid[1:0]);
 wire urgent_capture=cap_valid && cap_urgent && !(capture_yield && grant_native_waiting);
 reg [2:0] owner,grant;reg owner_write,grant_valid;
 reg owner_native_read;
 reg [2:0] held_valid;reg [95:0] held_data;
 reg [3:0] rr_onehot;reg [4:0] selected;
 wire [3:0] rr_req={out_ask,cap_ask,req_valid[1:0] & ~held_valid[1:0] & {2{!burst_first}}};
 wire engine_ready,engine_done,engine_take,engine_read_valid;
 wire [31:0] engine_data;
 generate if(SCAN_GUARD)begin:scan_guard
  reg busy,hold,owed;reg [4:0] pause;reg signed [9:0] scan_lead;
  wire scan_taken=engine_ready && selected[2],scan_done=engine_done && owner==2;
  always @(posedge clk)begin
   if(cold_reset)begin busy<=0;hold<=0;owed<=0;pause<=31;scan_lead<=0;end
   else begin
    if(engine_ready && (selected[3] || selected[4]))owed<=0;
    else if(hold && (cap_valid || out_valid))owed<=1;
    if(scan_taken)busy<=1;else if(scan_done)busy<=0;
    if(busy || scan_taken)pause<=0;else if(pause!=31)pause<=pause+1'b1;
    if(pause==31 && !scan_taken)scan_lead<=0;
    else if(scan_taken)begin if(scan_lead<10'sd400)scan_lead<=scan_lead+10'(SCAN_PACE);end
    else if(scan_lead>-10'sd500)scan_lead<=scan_lead-1'b1;
    hold<=scan_lead<0 && !scan_taken && (scan_done || (!busy && pause<5'(SCAN_GAP)));
   end
  end
  assign hold_bursts=hold;assign burst_owed=owed;
 end else begin:no_scan_guard
  assign hold_bursts=0;assign burst_owed=0;
 end endgenerate
 // The bridge holds the actual read word with its completion toggle. Native
 // RAM may consume it on completion; a stalled receiver gets the same word
 // in the existing held response registers. Never predict memory completion.
 wire native_reply=FAST_NATIVE_REPLY && owner_native_read && engine_done && !cold_reset;
 assign rsp_valid=held_valid | (native_reply ? 3'b001:3'b0);
 assign rsp_rdata={held_data[95:32],native_reply ? engine_data:held_data[31:0]};
 reg request_write;reg [22:0] request_address;reg [3:0] request_words,request_mask;
 reg [31:0] request_data;
 // The logical system/parity interface is unchanged. Only its parity
 // words move physically, leaving independent open rows in SDRAM bank2.
 // Bank0 holds native memory/VRAM/EMS; bank1 holds presentation frames.
 wire parity_word=request_address>=23'h40000 && request_address<23'h68000;
 wire [22:0] layout_address=PARITY_BANK2 && parity_word ?
   {2'b10,3'b0,request_address[17:0]}:request_address;
 // Bijective physical page layout for every owner. Swap two row bits with
 // bank bits, preserving all column bits and legal burst boundaries. This
 // affects storage locality only; logical/cache/DMA/loader addresses agree.
 wire [22:0] memory_address=ROW_BANK_INTERLEAVE ?
   {layout_address[9:8],layout_address[20:10],layout_address[22:21],layout_address[7:0]}:layout_address;
 // The selection stays one-hot through the wide address/data muxes, which
 // keeps the CPU/DMA-to-service path short.
 always @*begin
  case(slot)
   0:rr_onehot={rr_req[3] && !(|rr_req[2:0]),rr_req[2] && !(|rr_req[1:0]),rr_req[1] && !rr_req[0],rr_req[0]};
   1:rr_onehot={rr_req[3] && !(|rr_req[2:1]),rr_req[2] && !rr_req[1],rr_req[1],rr_req[0] && !(|rr_req[3:1])};
   2:rr_onehot={rr_req[3] && !rr_req[2],rr_req[2],rr_req[1] && !rr_req[2] && !rr_req[3] && !rr_req[0],rr_req[0] && !rr_req[2] && !rr_req[3]};
   3:rr_onehot={rr_req[3],rr_req[2] && !rr_req[3] && !rr_req[0] && !rr_req[1],rr_req[1] && !rr_req[3] && !rr_req[0],rr_req[0] && !rr_req[3]};
  endcase
  if(req_valid[2] && !held_valid[2])selected=5'b00100;
  else if(urgent_capture)selected=5'b01000;
  else selected={rr_onehot[3:2],1'b0,rr_onehot[1:0]};
  grant={selected[4],selected[3] | selected[2],selected[3] | selected[1]};
  grant_valid=|selected;
  request_write=selected[3] || (|(selected[2:0] & req_write));
  request_address=({23{selected[0]}} & req_address[0+:23]) |
                  ({23{selected[1]}} & req_address[23+:23]) |
                  ({23{selected[2]}} & req_address[46+:23]) |
                  ({23{selected[3]}} & cap_address) | ({23{selected[4]}} & out_address);
  request_words={3'b0,|selected[2:0]} | ({4{selected[3]}} & cap_words) | ({4{selected[4]}} & out_words);
  // Capture owns subsequent streamed words even when the arbiter has moved
  // on. Main board writes are one word, taken on acceptance.
  request_data=(engine_ready ? selected[3]:owner==3) ? cap_data:
    (({32{selected[0]}} & req_wdata[0+:32]) | ({32{selected[1]}} & req_wdata[32+:32]) | ({32{selected[2]}} & req_wdata[64+:32]));
  request_mask=(engine_ready ? selected[3]:owner==3) ? cap_mask:
    (({4{selected[0]}} & req_byte_enable[0+:4]) | ({4{selected[1]}} & req_byte_enable[4+:4]) | ({4{selected[2]}} & req_byte_enable[8+:4]));
  req_ready={3{engine_ready}} & selected[2:0];
 end
 assign cap_ready=engine_ready && selected[3];
 assign out_ready=engine_ready && selected[4];
 assign cap_take=engine_take && (engine_ready ? selected[3]:owner==3);
 assign cap_done=engine_done && owner==3;
 assign out_done=engine_done && owner==4;
 assign out_data_valid=engine_read_valid && owner==4;assign out_data=engine_data;
 generate if(MEMORY96)begin:fast_memory
 pc1640_sdram_stream_bridge #(.MEMORY_MHZ(96),.INIT_CYCLES(INIT_CYCLES*2),.REF_INTERVAL(REF_INTERVAL*2)) engine(
  .clk(clk),.memory_clk(memory_clk),.cold_reset(cold_reset),.request(grant_valid),.write(request_write),.address(memory_address),.words(request_words),
  .wdata(request_data),.byte_enable(request_mask),.ready(engine_ready),.done(engine_done),.write_take(engine_take),
  .read_valid(engine_read_valid),.rdata(engine_data),.initialized(initialized),
  .sd_address(sd_address),.sd_bank(sd_bank),.sd_cs_n(sd_cs_n),.sd_ras_n(sd_ras_n),.sd_cas_n(sd_cas_n),.sd_we_n(sd_we_n),
  .sd_cke(sd_cke),.sd_dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
 end else begin:service_memory
 pc1640_sdram_stream #(.CLOCK_MHZ(CLOCK_MHZ),.INIT_CYCLES(INIT_CYCLES),.REF_INTERVAL(REF_INTERVAL)) engine(
  .clk(clk),.cold_reset(cold_reset),.request(grant_valid),.write(request_write),.address(memory_address),.words(request_words),
  .wdata(request_data),.byte_enable(request_mask),.ready(engine_ready),.done(engine_done),.write_take(engine_take),
  .read_valid(engine_read_valid),.rdata(engine_data),.initialized(initialized),
  .sd_address(sd_address),.sd_bank(sd_bank),.sd_cs_n(sd_cs_n),.sd_ras_n(sd_ras_n),.sd_cas_n(sd_cas_n),.sd_we_n(sd_we_n),
  .sd_cke(sd_cke),.sd_dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
 end endgenerate
 always @(posedge clk)begin
  if(cold_reset)begin slot<=0;capture_yield<=0;owner<=0;owner_write<=0;owner_native_read<=0;held_valid<=0;held_data<=0;end
  else begin
   held_valid<=held_valid & ~rsp_ready;
   if(!native_waiting)capture_yield<=0;
   if(engine_ready && grant_valid)begin
    owner<=grant;owner_write<=request_write;
    owner_native_read<=selected[0] && !req_write[0] && req_address[0+:23]<23'h28000;
    if(grant==3 && native_waiting)capture_yield<=1;
    else if(grant<2)capture_yield<=0;
    case(grant)
     0:slot<=1;1:slot<=2;3:if(!urgent_capture)slot<=3;4:slot<=0;default:begin end
    endcase
   end
   if(engine_done && owner<3)begin
    /* verilator lint_off WIDTHTRUNC */ held_valid[owner]<=!(native_reply && rsp_ready[0]); /* verilator lint_on WIDTHTRUNC */ // owner is below 3 here; indexing with owner[1:0] is equivalent but Quartus maps it differently
    held_data[owner*32 +:32]<=owner_write ? 32'b0:engine_data;
   end
  end
 end
`ifndef SYNTHESIS
 // Reference round-robin selector, checked against the one-hot selector.
 // Only the accepted command is compared, not mux values while the engine
 // cannot accept a request.
 reg [2:0] reference_grant;reg reference_valid;reg [1:0] reference_candidate;reg [2:0] reference_sum;
 always @*begin
  reference_grant=0;reference_valid=0;reference_candidate=0;reference_sum=0;
  if(req_valid[2] && !rsp_valid[2])begin reference_grant=2;reference_valid=1;end
  else if(cap_valid && cap_urgent && !(capture_yield && native_waiting))begin reference_grant=3;reference_valid=1;end
  for(integer k=0;k<4;k=k+1)begin
   reference_sum={1'b0,slot}+3'(k);reference_candidate=reference_sum[1:0];
   if(!reference_valid)case(reference_candidate)
    0,1:if(req_valid[reference_candidate] && !rsp_valid[reference_candidate] && !burst_first)begin reference_grant={1'b0,reference_candidate};reference_valid=1;end
    2:if(cap_ask)begin reference_grant=3;reference_valid=1;end
    3:if(out_ask)begin reference_grant=4;reference_valid=1;end
   endcase
  end
 end
 always @(posedge clk)if(!cold_reset && engine_ready)begin
  assert(grant_valid==reference_valid && (!grant_valid || grant==reference_grant))
   else $fatal(1,"one-hot arbitration differs from the reference grant");
  if(grant_valid)begin
   assert(request_address==(reference_grant==3 ? cap_address:reference_grant==4 ? out_address:req_address[reference_grant*23+:23]))
    else $fatal(1,"one-hot accepted address differs from the reference");
   assert(request_words==(reference_grant==3 ? cap_words:reference_grant==4 ? out_words:4'd1))
    else $fatal(1,"one-hot accepted burst length differs from the reference");
   assert(request_write==(reference_grant==3 || (reference_grant<3 && req_write[reference_grant])))
    else $fatal(1,"one-hot accepted direction differs from the reference");
   if(request_write)begin
    assert(request_data==(reference_grant==3 ? cap_data:req_wdata[reference_grant*32+:32]))else $fatal(1,"one-hot write data differs");
    assert(request_mask==(reference_grant==3 ? cap_mask:req_byte_enable[reference_grant*4+:4]))else $fatal(1,"one-hot byte mask differs");
   end
  end
 end
 always @(posedge clk)if(!cold_reset && engine_ready)begin
  assert(!native_reply)else $fatal(1,"completion cannot coincide with engine acceptance");
  assert(held_valid==rsp_valid && grant_native_waiting==native_waiting)
   else $fatal(1,"held-response arbitration differs at an acceptance edge");
 end
 always @(posedge clk)if(PARITY_BANK2 && !cold_reset && engine_ready && grant_valid)
  assert(request_address<23'h400000)else $fatal(1,"bank2 reserved for relocated parity");
`endif
endmodule
