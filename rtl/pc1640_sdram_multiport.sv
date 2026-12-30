// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
`timescale 1ns/1ps
// Three synchronous independent clients; one response slot per port.
// p0=system/loader, p1=CPU VDU, p2=scanout. Addresses count 32-bit words.
// Work-conserving round robin, one indivisible BL2 per grant. Equal shares
// bound system-RAM waiting; a small scan FIFO absorbs the active-line bursts.
module pc1640_sdram_multiport #(
    parameter integer CLOCK_MHZ=48,
    parameter integer INIT_CYCLES=CLOCK_MHZ*200,
    parameter integer REF_INTERVAL=CLOCK_MHZ*7
)(
    input wire clk, input wire cold_reset,
    input wire [2:0] req_valid, output reg [2:0] req_ready,
    input wire [2:0] req_write,
    input wire [68:0] req_address,
    input wire [95:0] req_wdata, input wire [11:0] req_byte_enable,
    output reg [2:0] rsp_valid, input wire [2:0] rsp_ready,
    output reg [95:0] rsp_rdata,
    output wire initialized,
    output wire [12:0] sd_address, output wire [1:0] sd_bank,
    output wire sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,
    output wire [1:0] sd_dqm,
    output wire [15:0] dq_o,output wire dq_oe,input wire [15:0] dq_i
);
    reg [1:0] slot,grant,owner;
    reg grant_valid;
    wire engine_ready,engine_done;
    wire [31:0] engine_data;
    integer k;
    reg [1:0] candidate;
    reg [2:0] candidate_sum;
    always @* begin
        grant=0;grant_valid=0;
        candidate_sum=0;candidate=0;req_ready=0;
        for(k=0;k<3;k=k+1) begin
            candidate_sum={1'b0,slot}+{1'b0,k[1:0]};
            candidate=candidate_sum>=3 ? 2'(candidate_sum-3'd3) : candidate_sum[1:0];
            if(!grant_valid && req_valid[candidate] && !rsp_valid[candidate]) begin
                grant=candidate;grant_valid=1;
            end
        end
        if(engine_ready && grant_valid) req_ready[grant]=1;
    end
    pc1640_sdram_engine #(.CLOCK_MHZ(CLOCK_MHZ),.INIT_CYCLES(INIT_CYCLES),.REF_INTERVAL(REF_INTERVAL)) engine(
        .clk(clk),.cold_reset(cold_reset),.request(grant_valid),.ready(engine_ready),
        .write(req_write[grant]),.address(req_address[grant*23 +:23]),
        .wdata(req_wdata[grant*32 +:32]),.byte_enable(req_byte_enable[grant*4 +:4]),
        .done(engine_done),.rdata(engine_data),.initialized(initialized),
        .sd_address(sd_address),.sd_bank(sd_bank),.sd_cs_n(sd_cs_n),
        .sd_ras_n(sd_ras_n),.sd_cas_n(sd_cas_n),.sd_we_n(sd_we_n),
        .sd_cke(sd_cke),.sd_dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i)
    );
    always @(posedge clk) begin
        if(cold_reset) begin
            slot<=2;owner<=0;rsp_valid<=0;rsp_rdata<=0;
        end else begin
            rsp_valid<=rsp_valid & ~rsp_ready;
            if(engine_ready && grant_valid) begin
                owner<=grant;slot<=grant==2 ? 2'd0 : grant+1'b1;
            end
            if(engine_done) begin
                rsp_valid[owner]<=1;
                rsp_rdata[owner*32 +:32]<=engine_data;
            end
        end
    end
endmodule
