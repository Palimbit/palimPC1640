// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Byte parity for the 640 KiB RAM of the system memory port (CPU, DMA and
// loader), with a read cache in front of it.
// Word N has data at N and parity bytes at 0x40000+N, below VRAM at 0x80000.
// Each selected lane stores even parity in bit0 of the corresponding byte.
// The backing store must serialize requests; no CPU reply precedes parity write.
module pc1640_parity_memory #(parameter READ_CACHE=1,parameter integer CACHE_INDEX_BITS=10,parameter bit FAST_HIT_REPLY=1,parameter bit RAM_PARITY=0,parameter bit CODE_READ_AHEAD=1,parameter bit NATIVE_READ_BYPASS=1,parameter bit EARLY_NATIVE_MISS=0,parameter bit NATIVE_WRITE_BYPASS=0)(
 input wire clk,reset,
 input wire code_read,ahead_abort,ahead_invalidate,ahead_store_event,ahead_code_ale,
 input wire [19:0] ahead_code_address,output wire ahead_busy,
 input wire valid,output wire ready,input wire write,probe,input wire [22:0] address,
 input wire [31:0] wdata,input wire [3:0] be,
 output wire rsp_valid,input wire rsp_ready,output wire [31:0] rdata,
 output wire parity_error,rsp_cached,
 output wire mem_valid,input wire mem_ready,output wire mem_write,
 output wire [22:0] mem_address,output wire [31:0] mem_wdata,output wire [3:0] mem_be,
 input wire mem_rsp_valid,output wire mem_rsp_ready,input wire [31:0] mem_rdata
);
`ifndef SYNTHESIS
 initial if(CODE_READ_AHEAD && (!READ_CACHE || RAM_PARITY))$fatal(1,"code read ahead requires cached data-only RAM profile");
`endif
 generate if(!READ_CACHE)begin:uncached
  assign ahead_busy=0;
  assign rsp_cached=0;
  pc1640_parity_backing #(.RAM_PARITY(RAM_PARITY)) backing(.clean_word(),.bad_lanes(),.*);
 end else begin:cached
  // Direct-mapped cache of 32-bit words with 18-bit word-address tags.
  // This port is below CPU/DMA/loader arbitration: every backing write is
  // observed here. No write acknowledgement precedes data/parity completion.
  // Tags/data use synchronous RAM reads, not resettable flip-flop arrays.
  localparam integer CACHE_WORDS=1<<CACHE_INDEX_BITS,TAG_BITS=18-CACHE_INDEX_BITS;
  (* ramstyle="M9K" *) reg [31:0] words[0:CACHE_WORDS-1];
  (* ramstyle="M9K" *) reg [TAG_BITS:0] tags[0:CACHE_WORDS-1];
  localparam [2:0] IDLE=0,LOOKUP=1,REQUEST=2,WAIT_REPLY=3,REPLY=4;
  reg [2:0] state;
  reg clearing;reg [CACHE_INDEX_BITS-1:0] clear_index;
  reg saved_write,cacheable,saved_probe,reply_cached,saved_code;
  reg [22:0] saved_address;reg [31:0] saved_data;reg [3:0] saved_be;
  reg [31:0] data_q,reply_data;reg [TAG_BITS:0] tag_q;
  reg reply_bad;
  wire b_ready,b_reply,b_bad,b_cache_clean;wire [31:0] b_data;wire [3:0] b_bad_lanes;
  // Only RAM and the mirrored system ROS are cached. IGA ROM, hard disk ROM,
  // EMS and parity addresses are not cached.
  wire local_read=!write && (address<23'h28000 ||
       (address>=23'h3c000 && address<23'h40000));
  assign ready=state==IDLE && !clearing && !reset;
  wire lookup_hit=state==LOOKUP && tag_q=={1'b1,saved_address[17:CACHE_INDEX_BITS]};
  // The synchronous RAM output already holds the accepted read in LOOKUP.
  // A hit may be consumed at that edge; if stalled, latch the same word
  // before the unconditional RAM read can follow a different input address.
  wire fast_reply=FAST_HIT_REPLY && lookup_hit;
  // RAM reads without parity need no parity sequencer. The reply is the
  // backing response; if the client stalls, it is held in REPLY.
  wire direct_read=NATIVE_READ_BYPASS && !RAM_PARITY && !saved_write && !saved_probe && saved_address<23'h28000;
  // RAM writes without parity can use the backing port directly too. The
  // cache invalidation precedes launch, and REPLY waits for write
  // completion. DMA, loader and CPU share this serialized port.
  wire direct_write=NATIVE_WRITE_BYPASS && !RAM_PARITY && saved_write && !saved_probe && saved_address<23'h28000;
  wire direct_access=direct_read || direct_write;
  // The synchronous tag is already known in LOOKUP. A RAM read miss
  // can enter the backing at that edge. If stalled, REQUEST keeps exactly
  // the same bundle; an accepted request advances straight to WAIT_REPLY.
  wire early_native_miss=EARLY_NATIVE_MISS && direct_read && state==LOOKUP && !lookup_hit;
  wire direct_reply=direct_access && state==WAIT_REPLY && b_reply;
  assign rsp_valid=(state==REPLY || fast_reply || direct_reply) && !reset;
  assign rdata=fast_reply ? data_q:direct_reply ? b_data:reply_data;
  assign parity_error=fast_reply || direct_reply ? 1'b0:reply_bad;
  assign rsp_cached=(fast_reply || (state==REPLY && reply_cached)) && !reset;
  wire bm_valid,bm_ready,bm_write,bm_rsp_valid,bm_rsp_ready;
  wire [22:0] bm_address;wire [31:0] bm_wdata,bm_rdata;wire [3:0] bm_be;
  /* verilator lint_off UNUSEDSIGNAL */ wire af_valid;wire [19:0] af_address;wire [31:0] af_data; /* verilator lint_on UNUSEDSIGNAL */ // word address: the two low bits are not needed
  wire demand_fill=state==WAIT_REPLY && b_reply && cacheable && b_cache_clean;
  wire ahead_fill=CODE_READ_AHEAD && af_valid && !clearing && !ahead_abort && !ahead_invalidate &&
    !ahead_store_event && !(valid && write) && state!=LOOKUP &&
    !(state==IDLE && valid && ready) && !demand_fill;
  if(CODE_READ_AHEAD)begin:with_ahead
   pc1640_code_read_ahead predictor(.clk(clk),.cold_reset(reset),.abort(ahead_abort),.ram_640(1'b1),
    .invalidate(ahead_invalidate || (valid && write)),.store_event(ahead_store_event),
    .seed_valid(state==WAIT_REPLY && saved_code && !saved_probe && !saved_write && saved_address<23'h28000 && bm_rsp_valid && bm_rsp_ready),
    .seed_address({saved_address[17:0],2'b00}),.code_ale(ahead_code_ale),.code_address(ahead_code_address),
    .d_valid(bm_valid),.d_ready(bm_ready),.d_write(bm_write),.d_address(bm_address),.d_wdata(bm_wdata),.d_be(bm_be),
    .d_rsp_valid(bm_rsp_valid),.d_rsp_ready(bm_rsp_ready),.d_rdata(bm_rdata),
    .m_valid(mem_valid),.m_ready(mem_ready),.m_write(mem_write),.m_address(mem_address),.m_wdata(mem_wdata),.m_be(mem_be),
    .m_rsp_valid(mem_rsp_valid),.m_rsp_ready(mem_rsp_ready),.m_rdata(mem_rdata),
    .fill_valid(af_valid),.fill_address(af_address),.fill_data(af_data),.busy(ahead_busy));
  end else begin:without_ahead
   assign mem_valid=bm_valid;assign bm_ready=mem_ready;assign mem_write=bm_write;
   assign mem_address=bm_address;assign mem_wdata=bm_wdata;assign mem_be=bm_be;
   assign bm_rsp_valid=mem_rsp_valid;assign mem_rsp_ready=bm_rsp_ready;assign bm_rdata=mem_rdata;
   assign ahead_busy=0;assign af_valid=0;assign af_address=0;assign af_data=0;
  end
  wire old_ready,old_reply,old_bad,old_clean,old_valid,old_write,old_rsp_ready;
  wire [31:0] old_data,old_wdata;wire [22:0] old_address;wire [3:0] old_bad_lanes,old_be;
  assign b_ready=direct_access ? bm_ready:old_ready;
  assign b_reply=direct_access ? bm_rsp_valid:old_reply;
  assign b_data=direct_access ? bm_rdata:old_data;
  assign b_bad=direct_access ? 1'b0:old_bad;
  assign b_cache_clean=direct_access ? !saved_write:old_clean;
  assign b_bad_lanes=direct_access ? 4'b0:old_bad_lanes;
  assign bm_valid=direct_access ? ((state==REQUEST || early_native_miss) && !reset):old_valid;
  assign bm_write=direct_access ? saved_write:old_write;
  assign bm_address=direct_access ? saved_address:old_address;
  assign bm_wdata=direct_write ? saved_data:direct_read ? 32'b0:old_wdata;
  assign bm_be=direct_write ? saved_be:direct_read ? 4'hf:old_be;
  assign bm_rsp_ready=direct_access ? (state==WAIT_REPLY && !reset):old_rsp_ready;
  // ROM and EMS accesses go through pc1640_parity_backing; so do RAM writes
  // unless NATIVE_WRITE_BYPASS is set. The cache admits one request at a
  // time, so the selection holds until its response is latched or consumed.
  pc1640_parity_backing #(.RAM_PARITY(RAM_PARITY)) backing(.clk(clk),.reset(reset),
   .valid(state==REQUEST && !direct_access && !reset),.ready(old_ready),.write(saved_write),
   .address(saved_address),.wdata(saved_data),.be(cacheable ? 4'hf:saved_be),
   .rsp_valid(old_reply),.rsp_ready(state==WAIT_REPLY && !direct_access && !reset),.rdata(old_data),
   .parity_error(old_bad),.clean_word(old_clean),.bad_lanes(old_bad_lanes),
   .mem_valid(old_valid),.mem_ready(bm_ready && !direct_access),.mem_write(old_write),
   .mem_address(old_address),.mem_wdata(old_wdata),.mem_be(old_be),
   .mem_rsp_valid(bm_rsp_valid && !direct_access),.mem_rsp_ready(old_rsp_ready),.mem_rdata(bm_rdata));
  // Unconditional synchronous read, so Quartus infers block RAM. The output
  // is consumed only in LOOKUP, one clock after IDLE accepted that address.
  always @(posedge clk)begin
   data_q<=words[address[CACHE_INDEX_BITS-1:0]];tag_q<=tags[address[CACHE_INDEX_BITS-1:0]];
  end
  // Lookups never consume a read/write collision: IDLE accepts a read or a
  // write, fills occur in WAIT_REPLY, and scrub blocks new requests.
  always @(posedge clk)begin
   if(!reset)begin
    if(clearing)tags[clear_index]<=0;
    else if(state==IDLE && valid && ready)begin
     if(write)tags[address[CACHE_INDEX_BITS-1:0]]<=0;
    end else if(state==WAIT_REPLY && b_reply && cacheable && b_cache_clean)begin
     words[saved_address[CACHE_INDEX_BITS-1:0]]<=b_data;
     tags[saved_address[CACHE_INDEX_BITS-1:0]]<={1'b1,saved_address[17:CACHE_INDEX_BITS]};
    end else if(ahead_fill)begin
     words[af_address[CACHE_INDEX_BITS+1:2]]<=af_data;
     tags[af_address[CACHE_INDEX_BITS+1:2]]<={1'b1,af_address[19:CACHE_INDEX_BITS+2]};
    end
   end
  end
  always @(posedge clk)begin
   if(reset)begin
    state<=IDLE;clearing<=1;clear_index<=0;saved_write<=0;cacheable<=0;saved_probe<=0;reply_cached<=0;saved_code<=0;
    saved_address<=0;saved_data<=0;saved_be<=0;reply_data<=0;reply_bad<=0;
   end else begin
    if(clearing)begin
     clear_index<=clear_index+1'b1;if(&clear_index)clearing<=0;
    end
    case(state)
     IDLE:if(valid && ready)begin
      saved_write<=write;saved_address<=address;saved_data<=wdata;saved_be<=be;
      saved_probe<=probe;saved_code<=code_read && !write;cacheable<=local_read;reply_bad<=0;reply_cached<=0;
      state<=local_read ? LOOKUP:probe ? REPLY:REQUEST;
     end
     LOOKUP:if(tag_q=={1'b1,saved_address[17:CACHE_INDEX_BITS]})begin
      reply_data<=data_q;reply_bad<=0;reply_cached<=1;
      state<=FAST_HIT_REPLY && rsp_ready ? IDLE:REPLY;
     end else if(saved_probe)begin
      // T1 probes inspect only coherent cached words. A miss returns no
      // data and never touches backing RAM/parity or raises a parity fault.
      reply_data<=0;reply_bad<=0;reply_cached<=0;state<=REPLY;
     end else if(early_native_miss && b_ready)state<=WAIT_REPLY;
     else state<=REQUEST;
     REQUEST:if(b_ready)state<=WAIT_REPLY;
     WAIT_REPLY:if(b_reply)begin
      reply_data<=b_data;reply_bad<=cacheable ? |(b_bad_lanes & saved_be):b_bad;
      state<=direct_reply && rsp_ready ? IDLE:REPLY;
     end
     REPLY:if(rsp_ready)begin state<=IDLE;reply_bad<=0;end
     default:state<=IDLE;
    endcase
   end
  end
`ifndef SYNTHESIS
  initial if(CACHE_INDEX_BITS<4 || CACHE_INDEX_BITS>11)$fatal(1,"unsupported native cache size");
`endif
 end endgenerate
`ifndef SYNTHESIS
 always @(posedge clk)if(!reset && valid && ready && probe)begin
  assert(READ_CACHE && !write)else $fatal(1,"cache-only probe requires enabled read cache");
 end
`endif
endmodule

// Parity backing: each RAM byte has a parity byte at 0x40000 words above it.
// With RAM_PARITY=0 the parity transactions and the error report are left
// out and only the data is stored.
module pc1640_parity_backing #(parameter bit RAM_PARITY=1)(
 input wire clk,reset,
 input wire valid,output wire ready,input wire write,input wire [22:0] address,
 input wire [31:0] wdata,input wire [3:0] be,
 output reg rsp_valid,input wire rsp_ready,output reg [31:0] rdata,
 output reg parity_error,output reg clean_word,output reg [3:0] bad_lanes,
 output wire mem_valid,input wire mem_ready,output reg mem_write,
 output reg [22:0] mem_address,output reg [31:0] mem_wdata,output reg [3:0] mem_be,
 input wire mem_rsp_valid,output wire mem_rsp_ready,input wire [31:0] mem_rdata
);
 localparam [2:0] IDLE=0,DATA_REQ=1,DATA_WAIT=2,PARITY_REQ=3,PARITY_WAIT=4;
 reg [2:0] state;
 reg saved_write,check_parity;reg [22:0] saved_address;reg [3:0] saved_be;
 reg [31:0] saved_data;
 wire [31:0] parity_bytes={7'b0,^saved_data[31:24],7'b0,^saved_data[23:16],7'b0,^saved_data[15:8],7'b0,^saved_data[7:0]};
 assign ready=state==IDLE && !rsp_valid && !reset;
 assign mem_valid=(state==DATA_REQ || state==PARITY_REQ) && !reset;
 assign mem_rsp_ready=(state==DATA_WAIT || state==PARITY_WAIT) && !reset;
 reg bad;
 always @* begin
  bad=0;
  for(integer n=0;n<4;n=n+1)if(saved_be[n] && mem_rdata[n*8]!=(^saved_data[n*8 +:8]))bad=1;
 end
 always @(posedge clk)begin
  if(reset)begin state<=IDLE;rsp_valid<=0;rdata<=0;parity_error<=0;clean_word<=0;bad_lanes<=0;saved_write<=0;check_parity<=0;saved_address<=0;saved_be<=0;saved_data<=0;mem_write<=0;mem_address<=0;mem_wdata<=0;mem_be<=0;end
  else begin
   if(rsp_valid && rsp_ready)begin rsp_valid<=0;parity_error<=0;end
   case(state)
    IDLE:if(valid && ready)begin
     saved_write<=write;saved_address<=address;saved_be<=be;saved_data<=wdata;
     check_parity<=RAM_PARITY && address<23'h28000;parity_error<=0;clean_word<=0;bad_lanes<=0;
     mem_write<=write;mem_address<=address;mem_wdata<=wdata;mem_be<=be;state<=DATA_REQ;
    end
    DATA_REQ:if(mem_ready)state<=DATA_WAIT;
    DATA_WAIT:if(mem_rsp_valid)begin
     rdata<=mem_rdata;
     if(!saved_write)saved_data<=mem_rdata;
     if(check_parity)begin
      mem_write<=saved_write;mem_address<=23'h40000+saved_address;
      mem_wdata<=parity_bytes;mem_be<=saved_be;state<=PARITY_REQ;
     end else begin state<=IDLE;rsp_valid<=1;clean_word<=!saved_write;end
    end
    PARITY_REQ:if(mem_ready)state<=PARITY_WAIT;
    PARITY_WAIT:if(mem_rsp_valid)begin
     if(!saved_write)begin
      parity_error<=bad;clean_word<=!bad;
      for(integer n=0;n<4;n=n+1)bad_lanes[n]<=mem_rdata[n*8]!=(^saved_data[n*8 +:8]);
     end
     rsp_valid<=1;state<=IDLE;
    end
    default:state<=IDLE;
   endcase
  end
 end
endmodule
