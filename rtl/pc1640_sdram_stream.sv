// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// SDR SDRAM engine with open-row tracking and streams of 1 to 8 words.
// Addresses count 32-bit words. SDRAM is BL2/CL2, x16, four banks.
// Burst writes consume all words from a prefilled source. Read sinks reserve
// enough space before request; read_valid is not backpressured mid-burst.
module pc1640_sdram_stream #(
 parameter integer CLOCK_MHZ=48,INIT_CYCLES=CLOCK_MHZ*200,
 parameter integer REF_INTERVAL=CLOCK_MHZ*7,READ_CAPTURE_DELAY=0
)(
 input wire clk,cold_reset,request,write,input wire [22:0] address,
 input wire [3:0] words,input wire [31:0] wdata,input wire [3:0] byte_enable,
 output wire ready,done,write_take,output reg read_valid,output reg [31:0] rdata,
 output reg initialized,
 output reg [12:0] sd_address,output reg [1:0] sd_bank,
 output reg sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,output wire sd_cke,
 output reg [1:0] sd_dqm,output reg [15:0] dq_o,output reg dq_oe,
 input wire [15:0] dq_i
);
 localparam [4:0] I_WAIT=0,I_PRE=1,I_RP=2,I_REF=3,I_RFC=4,I_MRS=5,I_MRD=6,
  IDLE=7,DISPATCH=8,PRE_ONE=9,RP_ONE=10,ACT=11,RCD=12,
  READ_CMD=13,READ_RUN=14,WRITE_CMD=15,WRITE_SECOND=16,WRITE_WAIT=17,
  COMPLETE=18,PRE_ALL=19,RP_ALL=20,REF=21,RFC=22;
 localparam integer CW=$clog2(INIT_CYCLES+1),RW=$clog2(REF_INTERVAL+1);
 localparam integer RFC_CYCLES=(66*CLOCK_MHZ+999)/1000+1;
 reg [4:0] state;
 reg [CW-1:0] wait_count;reg [RW-1:0] refresh_count;reg [3:0] init_refreshes;
 reg [3:0] open_bank;reg [12:0] rows[0:3];
 /* verilator lint_off UNUSEDSIGNAL */ reg op_write;reg [22:0] op_address;reg [31:0] op_data;reg [3:0] op_mask; /* verilator lint_on UNUSEDSIGNAL */ // only the bank and row bits of the registered address are read
 reg [3:0] op_words,write_left,read_commands_left;reg [5:0] read_cycle;
 reg [15:0] read_lo;reg [7:0] column;
 wire refresh_due=refresh_count>=RW'(REF_INTERVAL);
 wire [1:0] bank=op_address[22:21];
 assign sd_cke=1;
 assign ready=initialized && state==IDLE && !refresh_due && !cold_reset;
 assign done=state==COMPLETE && !cold_reset;
 assign write_take=!cold_reset && ((ready && request && write) ||
  (state==WRITE_SECOND && write_left>1));
 // A registered remaining-CAS count avoids a word-count subtract/compare
 // chain in the half-cycle command/address path to the SDRAM pins.
 wire more_read_commands=read_cycle[0] && read_commands_left!=0;
 always @*begin
  sd_cs_n=0;sd_ras_n=1;sd_cas_n=1;sd_we_n=1;
  sd_address=0;sd_bank=bank;sd_dqm=0;dq_oe=0;
  dq_o=state==WRITE_SECOND ? op_data[31:16]:op_data[15:0];
  if(cold_reset || state==I_WAIT)sd_dqm=3;
  if(!cold_reset)case(state)
   I_PRE,PRE_ALL:begin sd_ras_n=0;sd_we_n=0;sd_address[10]=1;end
   I_REF,REF:begin sd_ras_n=0;sd_cas_n=0;end
   I_MRS:begin sd_ras_n=0;sd_cas_n=0;sd_we_n=0;sd_bank=0;sd_address=13'h021;end
   PRE_ONE:begin sd_ras_n=0;sd_we_n=0;end
   ACT:begin sd_ras_n=0;sd_address=op_address[20:8];end
   READ_CMD:begin sd_cas_n=0;sd_address[8:0]={column,1'b0};end
   READ_RUN:if(more_read_commands)begin sd_cas_n=0;sd_address[8:0]={column,1'b0};end
   WRITE_CMD:begin sd_cas_n=0;sd_we_n=0;sd_address[8:0]={column,1'b0};dq_oe=1;sd_dqm=~op_mask[1:0];end
   WRITE_SECOND:begin dq_oe=1;sd_dqm=~op_mask[3:2];end
   default:begin end
  endcase
 end
 always @(posedge clk)begin
  if(cold_reset)begin
   state<=I_WAIT;wait_count<=CW'(INIT_CYCLES-1);refresh_count<=0;init_refreshes<=0;
   initialized<=0;open_bank<=0;op_write<=0;op_address<=0;op_data<=0;op_mask<=0;
   op_words<=0;write_left<=0;read_commands_left<=0;column<=0;read_cycle<=0;read_lo<=0;rdata<=0;read_valid<=0;
   for(integer i=0;i<4;i=i+1)rows[i]<=0;
  end else begin
   read_valid<=0;
   if(initialized && !refresh_due)refresh_count<=refresh_count+1'b1;
   case(state)
    I_WAIT:if(wait_count==0)state<=I_PRE;else wait_count<=wait_count-1'b1;
    I_PRE:state<=I_RP;
    I_RP:state<=I_REF;
    I_REF:begin init_refreshes<=init_refreshes+1'b1;state<=I_RFC;wait_count<=CW'(RFC_CYCLES-2);end
    I_RFC:if(wait_count==0)begin if(init_refreshes==8)state<=I_MRS;else state<=I_REF;end else wait_count<=wait_count-1'b1;
    I_MRS:state<=I_MRD;
    I_MRD:begin state<=IDLE;initialized<=1;refresh_count<=0;end
    IDLE:if(refresh_due)state<=PRE_ALL;
     else if(request)begin
      op_write<=write;op_address<=address;op_data<=wdata;op_mask<=byte_enable;
      op_words<=words;write_left<=words;read_commands_left<=words-1'b1;column<=address[7:0];state<=DISPATCH;
`ifndef SYNTHESIS
      assert(words>=1 && words<=8 && {1'b0,address[7:0]}+{5'b0,words}<=9'd256)
       else $fatal(1,"invalid SDRAM stream length/row boundary");
`endif
     end
    DISPATCH:if(open_bank[bank] && rows[bank]==op_address[20:8])state<=op_write ? WRITE_CMD:READ_CMD;
     else state<=open_bank[bank] ? PRE_ONE:ACT;
    PRE_ONE:begin open_bank[bank]<=0;state<=RP_ONE;end
    RP_ONE:state<=ACT;
    ACT:begin open_bank[bank]<=1;rows[bank]<=op_address[20:8];state<=RCD;end
    RCD:state<=op_write ? WRITE_CMD:READ_CMD;
    READ_CMD:begin column<=column+1'b1;read_cycle<=0;state<=READ_RUN;end
    READ_RUN:begin
     if(more_read_commands)begin column<=column+1'b1;read_commands_left<=read_commands_left-1'b1;end
     if(read_cycle>=6'(READ_CAPTURE_DELAY+1) && (read_cycle[0] ^ 1'(READ_CAPTURE_DELAY)))read_lo<=dq_i;
     else if(read_cycle>=6'(READ_CAPTURE_DELAY+2))begin
      rdata<={dq_i,read_lo};read_valid<=1;
      if(read_cycle==({2'b0,op_words}<<1)+6'(READ_CAPTURE_DELAY))state<=COMPLETE;
     end
     read_cycle<=read_cycle+1'b1;
    end
    WRITE_CMD:state<=WRITE_SECOND;
    WRITE_SECOND:if(write_left==1)state<=WRITE_WAIT;
     else begin write_left<=write_left-1'b1;op_data<=wdata;op_mask<=byte_enable;column<=column+1'b1;state<=WRITE_CMD;end
    WRITE_WAIT:state<=COMPLETE;
    COMPLETE:state<=IDLE;
    PRE_ALL:begin open_bank<=0;state<=RP_ALL;end
    RP_ALL:state<=REF;
    REF:begin refresh_count<=0;wait_count<=CW'(RFC_CYCLES-2);state<=RFC;end
    RFC:if(wait_count==0)state<=IDLE;else wait_count<=wait_count-1'b1;
    default:state<=I_WAIT;
   endcase
  end
 end
endmodule
