// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// SDR SDRAM: 4 banks x 8192 rows x 512 x16, BL2 sequential, CAS2.
// Conservative 48/96 MHz command profiles. No PLL/pad/capture-phase guarantee.
module pc1640_sdram_engine #(
    parameter integer CLOCK_MHZ = 48,
    parameter integer INIT_CYCLES = CLOCK_MHZ*200,
    parameter integer REF_INTERVAL = CLOCK_MHZ*7
)(
    input wire clk, input wire cold_reset,
    input wire request, output wire ready,
    input wire write, input wire [22:0] address,
    input wire [31:0] wdata, input wire [3:0] byte_enable,
    output wire done, output wire [31:0] rdata,
    output reg initialized,
    output reg [12:0] sd_address, output reg [1:0] sd_bank,
    output reg sd_cs_n, output reg sd_ras_n,
    output reg sd_cas_n, output reg sd_we_n,
    output wire sd_cke, output reg [1:0] sd_dqm,
    output reg [15:0] dq_o, output reg dq_oe,
    input wire [15:0] dq_i
);
    localparam [4:0] I_WAIT=0,I_PRE=1,I_RP=2,I_REF=3,I_RFC=4,
        I_MRS=5,I_MRD=6,IDLE=7,ACT=8,RCD=9,READ_CMD=10,
        READ_WAIT=11,READ_SECOND=12,WRITE_CMD=13,WRITE_SECOND=14,
        WRITE_WAIT=15,PRE=16,RP=17,COMPLETE=18,REF=19,RFC=20;
    localparam integer CW = $clog2(INIT_CYCLES+1);
    localparam integer RW = $clog2(REF_INTERVAL+1);
    localparam integer RFC_CYCLES = (66*CLOCK_MHZ+999)/1000+1;
    reg [4:0] state;
    reg [CW-1:0] wait_count;
    reg [RW-1:0] refresh_count;
    reg [3:0] init_refreshes;
    reg op_write;
    reg [22:0] op_address;
    reg [31:0] op_data;
    reg [3:0] op_mask;
    reg [15:0] read_lo,read_hi;
    wire refresh_due = 32'(refresh_count) == REF_INTERVAL;
    assign ready = initialized && state == IDLE && !refresh_due && !cold_reset;
    assign done = state == COMPLETE && !cold_reset;
    assign rdata = op_write ? 32'b0 : {read_hi,read_lo};
    assign sd_cke = 1'b1;
    // The physical clock belongs to the later board PHY. These signals are
    // stable before the SDRAM command-sampling edge in this synchronous model.
    always @* begin
        sd_cs_n=0; sd_ras_n=1; sd_cas_n=1; sd_we_n=1;
        sd_address=0; sd_bank=op_address[22:21]; sd_dqm=0;
        // DQ is high-Z outside writes. Keep the inactive data value ungated:
        // a reset/command decode mux here unnecessarily lengthens the pad path.
        dq_o=state==WRITE_SECOND ? op_data[31:16] : op_data[15:0];dq_oe=0;
        if (cold_reset || state==I_WAIT) sd_dqm=2'b11;
        if (!cold_reset) case(state)
            I_PRE: begin sd_ras_n=0;sd_we_n=0;sd_address[10]=1;end
            I_REF,REF: begin sd_ras_n=0;sd_cas_n=0;end
            I_MRS: begin
                sd_ras_n=0;sd_cas_n=0;sd_we_n=0;
                sd_bank=0;sd_address=13'h021; // BL2, sequential, CL2, burst writes
            end
            ACT: begin sd_ras_n=0;sd_address=op_address[20:8];end
            READ_CMD: begin
                sd_cas_n=0;sd_address[8:0]={op_address[7:0],1'b0};
            end
            WRITE_CMD: begin
                sd_cas_n=0;sd_we_n=0;
                sd_address[8:0]={op_address[7:0],1'b0};
                dq_oe=1;sd_dqm=~op_mask[1:0];
            end
            WRITE_SECOND: begin
                dq_oe=1;sd_dqm=~op_mask[3:2];
            end
            PRE: begin sd_ras_n=0;sd_we_n=0;end
            default: begin end
        endcase
    end
    always @(posedge clk) begin
        if(cold_reset) begin
            state<=I_WAIT; wait_count<=CW'(INIT_CYCLES-1);
            refresh_count<=0;init_refreshes<=0;initialized<=0;
            op_address<=0;op_write<=0;op_data<=0;op_mask<=0;
            read_lo<=0;read_hi<=0;
        end else begin
            if(initialized && !refresh_due) refresh_count<=refresh_count+1'b1;
            case(state)
                I_WAIT: if(wait_count==0) state<=I_PRE;
                        else wait_count<=wait_count-1'b1;
                I_PRE: begin state<=I_RP;wait_count<=0;end // tRP >=2 clocks
                I_RP: state<=I_REF;
                I_REF: begin
                    init_refreshes<=init_refreshes+1'b1;
                    state<=I_RFC;wait_count<=CW'(RFC_CYCLES-2);
                end
                I_RFC: if(wait_count==0) begin
                    if(init_refreshes==8) state<=I_MRS;else state<=I_REF;
                end else wait_count<=wait_count-1'b1;
                I_MRS: state<=I_MRD;
                I_MRD: begin state<=IDLE;initialized<=1;refresh_count<=0;end
                IDLE: if(refresh_due) state<=REF;
                      else if(request) begin
                          op_write<=write;op_address<=address;
                          op_data<=wdata;op_mask<=byte_enable;state<=ACT;
                      end
                ACT: state<=RCD; // ACT->READ/WRITE >=2 clocks
                RCD: if(op_write) state<=WRITE_CMD;else state<=READ_CMD;
                READ_CMD: begin state<=READ_WAIT;wait_count<=1;end
                READ_WAIT: if(wait_count==0) begin read_lo<=dq_i;state<=READ_SECOND;end
                           else wait_count<=wait_count-1'b1;
                READ_SECOND: begin read_hi<=dq_i;state<=PRE;end
                WRITE_CMD: state<=WRITE_SECOND;
                WRITE_SECOND: begin state<=WRITE_WAIT;wait_count<=0;end
                WRITE_WAIT: state<=PRE; // last data->PRE >=2 clocks
                PRE: state<=RP;
                RP: state<=COMPLETE;
                COMPLETE: state<=IDLE;
                REF: begin refresh_count<=0;wait_count<=CW'(RFC_CYCLES-2);state<=RFC;end
                RFC: if(wait_count==0) state<=IDLE;
                     else wait_count<=wait_count-1'b1;
                default: state<=I_WAIT;
            endcase
        end
    end
endmodule
