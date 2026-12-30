// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// 8237 DMA byte transfers between an I/O device and RAM, ROM, EMS or the
// video memory aperture. Each device request is accepted once; each accepted
// target reply is drained. Video memory is reached through the graphics
// adapter, never through the system memory port.
module pc1640_dma_bus48(
    input wire clk,reset,abort,granted,hd_rom_enabled,
    input wire ems_enable,input wire [31:0] ems_pages,
    input wire valid,output wire ready,input wire [19:0] address,input wire [1:0] channel,kind,
    output wire rsp_valid,input wire rsp_ready,output reg error,
    output wire m_valid,input wire m_ready,output wire m_write,output wire [22:0] m_address,
    output wire [31:0] m_wdata,output wire [3:0] m_be,input wire m_rsp_valid,
    output wire m_rsp_ready,input wire [31:0] m_rdata,
    output wire v_valid,input wire v_ready,output wire v_write,output wire [19:0] v_address,
    output wire [7:0] v_wdata,input wire v_rsp_valid,output wire v_rsp_ready,input wire [7:0] v_rdata,input wire v_error,
    output wire dev_valid,input wire dev_ready,output wire dev_write,output wire [1:0] dev_channel,
    output wire [7:0] dev_wdata,input wire dev_rsp_valid,output wire dev_rsp_ready,input wire [7:0] dev_rdata,input wire dev_error,
    output wire idle
);
    localparam [3:0] IDLE=0,DEV=1,DEVWAIT=2,MEM=3,MEMWAIT=4,VIDEO=5,VIDWAIT=6,DONE=7;
    reg [3:0] state;reg [19:0] a;reg [1:0] ch,t;reg [7:0] data;reg canceled;
    reg ems_cycle,ems_unmapped;reg [6:0] ems_page;
    wire incoming_ems=ems_enable && address[19:16]==4'hd;
    wire [7:0] selected_ems_page=ems_pages[address[15:14]*8+:8];
    wire ram_address=a<20'ha0000;wire rom_address=a>=20'hfc000 || (hd_rom_enabled && a>=20'hc8000 && a<20'hc9000);
    wire video_address=a>=20'ha0000 && a<=20'hbffff;
    wire writing=t==1;
    assign idle=state==IDLE;assign ready=idle && granted && !abort && !reset;
    assign rsp_valid=state==DONE && !reset;
    assign m_valid=state==MEM && !abort && !reset;
    assign m_write=writing;assign m_address=ems_cycle ? {4'b0010,ems_page,a[13:2]}:{5'b0,a[19:2]};assign m_wdata={4{data}};assign m_be=4'b1<<a[1:0];
    assign m_rsp_ready=state==MEMWAIT && !reset;
    assign v_valid=state==VIDEO && !abort && !reset;
    assign v_write=writing;assign v_address=a;assign v_wdata=data;assign v_rsp_ready=state==VIDWAIT && !reset;
    assign dev_valid=state==DEV && !abort && !reset;assign dev_write=t==2;assign dev_channel=ch;assign dev_wdata=(ems_cycle && ems_unmapped && t==2) ? 8'hff:data;
    assign dev_rsp_ready=state==DEVWAIT && !reset;
    task automatic memory_target;
        begin
            if(ems_cycle)state<=ems_unmapped ? DONE:MEM;
            else if(ram_address || (rom_address && !writing))state<=MEM;
            else if(video_address)state<=VIDEO;
            else begin error<=1;state<=DONE;end
        end
    endtask
    always @(posedge clk)begin
        if(reset)begin state<=IDLE;a<=0;ch<=0;t<=0;data<=0;error<=0;canceled<=0;ems_cycle<=0;ems_unmapped<=0;ems_page<=0;end
        else begin
            if(abort)canceled<=1;
            case(state)
                IDLE:begin
                    // Payload may track while idle; only valid&&ready commits
                    // a transfer. Keep the CPU-side grant out of its enable.
                    a<=address;ch<=channel;t<=kind;
                    ems_cycle<=incoming_ems;ems_unmapped<=selected_ems_page[7];ems_page<=selected_ems_page[6:0];
                    if(valid && ready)begin
                    error<=0;canceled<=0;
                    // Validate destination before consuming an I/O byte.
                    // Verify: the 8237A acknowledges the device and counts, but gives no
                    // memory or I/O command. The device sees its byte taken; the byte is
                    // dropped and no error is reported. Channel 0 has no device.
                    if(kind==0)state<=channel==0 ? DONE:DEV;
                    else if(kind==3 || !(incoming_ems || address<20'ha0000 || (kind==2 && (address>=20'hfc000 || (hd_rom_enabled && address>=20'hc8000 && address<20'hc9000))) || (address>=20'ha0000 && address<=20'hbffff)))begin error<=1;state<=DONE;end
                    else if(kind==1)state<=DEV;
                    else if(incoming_ems && selected_ems_page[7])begin state<=DEV;end
                    else if(address>=20'ha0000 && address<=20'hbffff)state<=VIDEO;else state<=MEM;
                end
                end
                DEV:if(abort)state<=DONE;else if(dev_ready)state<=DEVWAIT;
                DEVWAIT:if(dev_rsp_valid)begin
                    if(dev_error && t!=0)begin error<=1;state<=DONE;end
                    else if(abort || canceled || t!=1)state<=DONE;
                    else begin data<=dev_rdata;memory_target();end
                end
                MEM:if(abort)state<=DONE;else if(m_ready)state<=MEMWAIT;
                MEMWAIT:if(m_rsp_valid)begin
                    if(abort || canceled || writing)state<=DONE;
                    else begin data<=m_rdata[a[1:0]*8 +:8];state<=DEV;end
                end
                VIDEO:if(abort)state<=DONE;else if(v_ready)state<=VIDWAIT;
                VIDWAIT:if(v_rsp_valid)begin
                    if(v_error)begin error<=1;state<=DONE;end
                    else if(abort || canceled || writing)state<=DONE;
                    else begin data<=v_rdata;state<=DEV;end
                end
                DONE:if(rsp_ready)state<=IDLE;
                default:state<=IDLE;
            endcase
        end
    end
endmodule
