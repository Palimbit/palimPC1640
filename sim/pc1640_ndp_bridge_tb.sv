// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// The 8086 and the 8087 socket on the machine's CPU memory path: the CPU bus
// adapter (pc1640_cpu_bus48) and the RAM read cache with its code read-ahead
// (pc1640_parity_memory), wired as in pc1640_core, in front of a memory port
// of LATENCY service clocks, so that CPU and 8087 cycles take wait states.
// READY and read data reach the CPU on the opposite service edge, and reads
// of the 640 KiB and of the ROS take the direct READY path when DIRECT is
// set, as in pc1640_core. REFRESH adds DMA requests on RQ/GT0 and TIMER a
// periodic interrupt.
// The program, at 1234:0100, first does I/O, a string move, the CRTC loading
// loop of the ROS (a LOOP that flushes the queue while a code fetch is still
// on the bus) and the ROS 8087 probe. It then stores A55Ah at an odd address,
// executes FNINIT and FNSTCW to that word without WAIT, waits in a loop and
// reads it back: an 8087 stores 03FFh, an empty socket leaves A55Ah.
// Functional simulation only.
`timescale 1ns/1ps
module pc1640_ndp_bridge_tb #(parameter bit FITTED=1,parameter bit DIRECT=1,parameter integer LATENCY=6,parameter integer REFRESH=0,parameter integer TIMER=0);
    reg clk=0;always #10.4167 clk=!clk;
    // Raised after time zero so that the asynchronous resets see an edge.
    reg cold_reset=0,efi=0;
    always @(posedge clk)efi<=!efi;
    reg [31:0] ram [0:262143];
    wire cpu_clk,cpu_reset,reset_pin,ready_pin,cpu_owned,rq1_grant,halted,unsupported;
    wire [15:0] ad_out,ad_oe;wire [3:0] a_out;wire a_oe,bhe_n,bhe_oe,ale,mrdc_n,mwtc_n,amwc_n,iorc_n,iowc_n,inta_n;
    wire [2:0] status;wire [1:0] qs;
    wire rq1_n,test_pin,nmi,dma_rq_n,dma_grant;
    reg timer_irq=0;
    wire bus_ale,bus_bhe_n,bus_mrdc_n,bus_mwtc_n,bus_amwc_n;wire [15:0] bus_ad;wire [3:0] bus_a;wire [2:0] bus_status;
    wire [2:0] cpu_bus_kind;wire [19:0] cpu_bus_address;
    wire direct_ram_read=DIRECT && (cpu_bus_kind==0 || cpu_bus_kind==1) && (!cpu_bus_address[19] || cpu_bus_address[19:17]==3'b100);
    reg cpu_bus_ready,service_cpu_reset;reg [15:0] cpu_ad_in;wire bus_ready;wire [15:0] ad_in;
    always @(negedge clk)begin
        if(cold_reset)begin cpu_bus_ready<=0;cpu_ad_in<=16'hffff;end
        else begin cpu_bus_ready<=bus_ready;cpu_ad_in<=ad_in;end
    end
    always @(posedge clk)service_cpu_reset<=cold_reset || cpu_reset;
    /* verilator lint_off PINCONNECTEMPTY */
    palim8086_isolated processor(.ready_direct(direct_ram_read),
        .efi(efi),.power_reset(cold_reset),.csync(1'b0),.res_n(!cold_reset),.rdy1(cpu_bus_ready),.rdy2(1'b0),.aen1(1'b0),.aen2(1'b1),.async_mode(1'b0),
        .intr_pin(timer_irq),.nmi_pin(nmi),.test_pin(test_pin),
        .clk(cpu_clk),.pclk(),.reset_pin(reset_pin),.reset(cpu_reset),.ready(ready_pin),.intr(),.nmi(),.test_busy(),
        .prefetch_enable(1'b1),.start(1'b0),.state_load(1'b0),.run(1'b1),.initial_state(224'b0),
        .architectural_state(),.load_ready(),.idle(),.retired(),.unsupported(unsupported),.halted(halted),
        .interrupt_taken(),.interrupt_kind(),.unsupported_opcode(),.eu_state(),
        .ad_in(cpu_ad_in),.rq0_n(dma_rq_n),.rq1_n(rq1_n),.rq0_drive_low(dma_grant),.rq1_drive_low(rq1_grant),.bus_owned(cpu_owned),
        .ad_out(ad_out),.ad_oe(ad_oe),.a_status_out(a_out),.a_status_oe(a_oe),.bhe_status_out(bhe_n),.bhe_status_oe(bhe_oe),
        .status(status),.status_oe(),.lock_n(),.lock_oe(),.rd_n(),.ale(ale),.den(),.dt_r(),
        .mrdc_n(mrdc_n),.mwtc_n(mwtc_n),.amwc_n(amwc_n),.iorc_n(iorc_n),.iowc_n(iowc_n),.aiowc_n(),.inta_n(inta_n),
        .qs(qs),.phase(),.bus_kind(cpu_bus_kind),.bus_address(cpu_bus_address),.bus_lanes(),.bus_data(),.queue_valid(),.queue_take(),
        .queue_first(),.redirect_active(),.queue_byte(),.queue_count(),.queue_contents());
    pc1640_ndp_socket socket(.clk(clk),.cpu_clk(cpu_clk),.cold_reset(cold_reset),.fitted(FITTED),
        .cpu_reset_pin(reset_pin),.cpu_ready_pin(ready_pin),.cpu_rq1_grant(rq1_grant),
        .cpu_qs(qs),.cpu_ad_out(ad_out),.cpu_ad_oe(ad_oe),.cpu_ad_in(cpu_ad_in),
        .cpu_a(a_out),.cpu_a_oe(a_oe),.cpu_bhe_n(bhe_n),.cpu_bhe_oe(bhe_oe),.cpu_status(status),
        .cpu_ale(ale),.cpu_mrdc_n(mrdc_n),.cpu_mwtc_n(mwtc_n),.cpu_amwc_n(amwc_n),.test_pin(1'b0),.nmi_pin(1'b0),
        .cpu_rq1_n(rq1_n),.cpu_test_pin(test_pin),.nmi_source(nmi),
        .bus_ale(bus_ale),.bus_ad(bus_ad),.bus_a(bus_a),.bus_bhe_n(bus_bhe_n),.bus_status(bus_status),
        .bus_mrdc_n(bus_mrdc_n),.bus_mwtc_n(bus_mwtc_n),.bus_amwc_n(bus_amwc_n));
    // Timer interrupt: every TIMER service clocks (0: none) INTR rises and
    // stays high until the interrupt is acknowledged; the vector is 08h.
    integer timer_count=0,interrupts=0;reg last_inta;
    always @(posedge clk)if(TIMER!=0 && !cold_reset)begin
        timer_count<=timer_count+1;last_inta<=!inta_n;
        if(timer_count>=TIMER && !timer_irq)begin timer_irq<=1;timer_count<=0;end
        if(!inta_n && !last_inta && timer_irq)begin timer_irq<=0;interrupts<=interrupts+1;end
    end
    // DMA refresh on RQ/GT0: every REFRESH service clocks (0: none) a request
    // that holds the bus for 24 service clocks once granted.
    wire dma_granted;
    reg dma_hrq=0;integer refresh_count=0,dma_hold=0,dma_cycles=0;
    pc1640_dma_rqgt dma_arbitration(.cpu_clk(cpu_clk),.reset(cold_reset),.hrq(dma_hrq),.cpu_grant(dma_grant),
        .cpu_reset(cpu_reset),.cpu_owned(cpu_owned),.rq_n(dma_rq_n),.granted(dma_granted));
    // The 8087 has the bus from its grant on RQ/GT1 until the CPU owns it
    // again. DMA must wait for that; ndp_waits counts the requests that did.
    reg ndp_has_bus=0,last_granted=0,waited=0;integer ndp_waits=0;
    always @(posedge clk)begin
        last_granted<=dma_granted;
        if(rq1_grant)ndp_has_bus<=1;else if(cpu_owned || cpu_reset)ndp_has_bus<=0;
        if(dma_granted && !last_granted && (ndp_has_bus || rq1_grant))$fatal(1,"DMA granted while the 8087 holds the bus");
        if(!dma_hrq)waited<=0;
        else if(!dma_granted && ndp_has_bus && !waited)begin waited<=1;ndp_waits<=ndp_waits+1;end
    end
    always @(posedge clk)if(REFRESH!=0 && !cold_reset)begin
        refresh_count<=refresh_count+1;
        if(refresh_count>=REFRESH && !dma_hrq)begin dma_hrq<=1;refresh_count<=0;dma_hold<=0;end
        if(dma_hrq && dma_granted)begin
            dma_hold<=dma_hold+1;
            if(cpu_owned)$fatal(1,"CPU drives the bus during a DMA grant");
            if(dma_hold==24)begin dma_hrq<=0;dma_cycles<=dma_cycles+1;end
        end
    end
    // CPU bus adapter, then the RAM read cache with the code read-ahead, then
    // the memory port.
    wire m_valid,m_ready,m_write,m_rsp_valid,m_rsp_ready,m_probe,m_code,m_ale_event,m_rsp_cached;
    wire [22:0] m_address;wire [31:0] m_wdata,m_rdata;wire [3:0] m_be;
    wire p_valid,p_write,p_rsp_ready;wire [22:0] p_address;wire [31:0] p_wdata;wire [3:0] p_be;
    reg p_busy=0,p_rsp_valid=0;reg [31:0] p_rdata;integer p_count=0;
    wire p_ready=!p_busy;
    wire v_valid,v_rsp_ready,x_valid,x_rsp_ready,a_valid,a_rsp_ready;
    reg v_rsp=0,x_rsp=0,a_rsp=0;
    pc1640_cpu_bus48 bus_adapter(.bus_status(bus_status),.m_probe(m_probe),.m_code(m_code),.m_ale_event(m_ale_event),.m_rsp_cached(m_rsp_cached),
        .ems_enable(1'b0),.ems_pages(32'h0),
        .clk(clk),.cold_reset(cold_reset),.abort(service_cpu_reset),.video_fast(1'b0),
        .ale(bus_ale),.ad_out(bus_ad),.a_out(bus_a),.bhe_n(bus_bhe_n),
        .mrdc_n(bus_mrdc_n),.mwtc_n(bus_mwtc_n),.amwc_n(bus_amwc_n),.iorc_n(iorc_n),.iowc_n(iowc_n),.inta_n(inta_n),
        .ready(bus_ready),.ad_in(ad_in),.idle(),.fault(),.fault_address(),
        .v_valid(v_valid),.v_ready(1'b1),.v_write(),.v_address(),.v_wdata(),
        .v_rsp_valid(v_rsp),.v_rsp_ready(v_rsp_ready),.v_rdata(8'hff),.v_error(1'b0),
        .io_write(),.io_read(),.io_address(),.io_wdata(),
        .iga_enabled(1'b1),.foreign_fonts(1'b0),.hd_rom_enabled(1'b0),
        .m_valid(m_valid),.m_ready(m_ready),.m_write(m_write),.m_address(m_address),.m_wdata(m_wdata),.m_be(m_be),
        .m_rsp_valid(m_rsp_valid),.m_rsp_ready(m_rsp_ready),.m_rdata(m_rdata),
        .x_valid(x_valid),.x_ready(1'b1),.x_write(),.x_address(),.x_wdata(),
        .x_rsp_valid(x_rsp),.x_rsp_ready(x_rsp_ready),.x_rdata(8'hff),.x_error(1'b0),
        .a_valid(a_valid),.a_ready(1'b1),.a_rsp_valid(a_rsp),.a_rsp_ready(a_rsp_ready),.a_rdata(8'h08),.a_error(1'b0),.inta_end(),
        .cycles_completed(),.bytes_completed(),.io_pulses(),.state_probe());
    pc1640_parity_memory parity(.clk(clk),.reset(cold_reset),
        .code_read(!dma_granted && m_code),
        .ahead_abort(service_cpu_reset || dma_granted),
        .ahead_invalidate(dma_granted),.ahead_busy(),
        .ahead_store_event(m_ale_event && bus_status==6),
        .ahead_code_ale(m_ale_event && bus_status==4),.ahead_code_address({bus_a,bus_ad}),
        .valid(m_valid),.ready(m_ready),.write(m_write),.probe(!dma_granted && m_probe),.address(m_address),.wdata(m_wdata),.be(m_be),
        .rsp_valid(m_rsp_valid),.rsp_cached(m_rsp_cached),.rsp_ready(m_rsp_ready),.rdata(m_rdata),.parity_error(),
        .mem_valid(p_valid),.mem_ready(p_ready),.mem_write(p_write),.mem_address(p_address),.mem_wdata(p_wdata),.mem_be(p_be),
        .mem_rsp_valid(p_rsp_valid),.mem_rsp_ready(p_rsp_ready),.mem_rdata(p_rdata));
    /* verilator lint_on PINCONNECTEMPTY */
    // Display memory, I/O and interrupt acknowledge answer FFh at once.
    always @(posedge clk)begin
        if(v_valid)v_rsp<=1;else if(v_rsp_ready)v_rsp<=0;
        if(x_valid)x_rsp<=1;else if(x_rsp_ready)x_rsp<=0;
        if(a_valid)a_rsp<=1;else if(a_rsp_ready)a_rsp<=0;
    end
    // Memory port: one request at a time, answered LATENCY clocks later.
    reg [22:0] pending_address;reg pending_write;reg [31:0] pending_data;reg [3:0] pending_be;integer k;
    always @(posedge clk)begin
        if(p_valid && p_ready)begin
            p_busy<=1;p_count<=LATENCY;pending_address<=p_address;pending_write<=p_write;pending_data<=p_wdata;pending_be<=p_be;
        end else if(p_busy && !p_rsp_valid)begin
            if(p_count>0)p_count<=p_count-1;
            else begin
                if(pending_write)for(k=0;k<4;k=k+1)if(pending_be[k])ram[pending_address[17:0]][8*k+:8]<=pending_data[8*k+:8];
                p_rdata<=ram[pending_address[17:0]];p_rsp_valid<=1;
            end
        end else if(p_rsp_valid && p_rsp_ready)begin p_rsp_valid<=0;p_busy<=0;end
    end
    integer clocks=0,ndp_writes=0,ndp_reads=0;reg last_write,last_read;
    always @(posedge clk)begin
        clocks<=clocks+1;last_write<=!bus_mwtc_n;last_read<=!bus_mrdc_n;
        if(!bus_mwtc_n && !last_write && !cpu_owned)ndp_writes<=ndp_writes+1;
        if(!bus_mrdc_n && !last_read && !cpu_owned)ndp_reads<=ndp_reads+1;
`ifdef TRACE
        if(bus_ale)$display("%0d ale %05x st=%0d own=%0d",clocks,{bus_a,bus_ad},bus_status,cpu_owned);
`endif
    end
    function [7:0] peek(input [19:0] at);peek=ram[at[19:2]][8*at[1:0]+:8];endfunction
    task poke(input [19:0] at,input [7:0] value);ram[at[19:2]][8*at[1:0]+:8]=value;endtask
    integer i,n;reg [7:0] code [0:127];
    localparam [19:0] BASE=20'h12340;
    initial begin
        #1 cold_reset=1;
        for(i=0;i<262144;i=i+1)ram[i]=32'hf4f4f4f4;
        // FFFF0: JMP FAR 1234:0100
        poke(20'hffff0,8'hea);poke(20'hffff1,8'h00);poke(20'hffff2,8'h01);poke(20'hffff3,8'h34);poke(20'hffff4,8'h12);
        n=0;
        code[n]=8'h0e;code[n+1]=8'h1f;n=n+2;                                                           // PUSH CS; POP DS
        // Machine activity before the test: interrupts, I/O and a string move.
        code[n]=8'hbc;code[n+1]=8'h00;code[n+2]=8'h80;n=n+3;                                           // MOV SP,8000h
        code[n]=8'hfb;n=n+1;                                                                           // STI
        code[n]=8'hb9;code[n+1]=8'h40;code[n+2]=8'h00;n=n+3;                                           // MOV CX,0040h
        code[n]=8'he4;code[n+1]=8'h40;n=n+2;                                                           // IN AL,40h
        code[n]=8'he6;code[n+1]=8'h61;n=n+2;                                                           // OUT 61h,AL
        code[n]=8'he2;code[n+1]=8'hfa;n=n+2;                                                           // LOOP back to IN
        code[n]=8'h1e;code[n+1]=8'h07;n=n+2;                                                           // PUSH DS; POP ES
        code[n]=8'hbe;code[n+1]=8'h00;code[n+2]=8'h04;n=n+3;                                           // MOV SI,0400h
        code[n]=8'hbf;code[n+1]=8'h00;code[n+2]=8'h05;n=n+3;                                           // MOV DI,0500h
        code[n]=8'hb9;code[n+1]=8'h40;code[n+2]=8'h00;n=n+3;                                           // MOV CX,0040h
        code[n]=8'hf3;code[n+1]=8'ha5;n=n+2;                                                           // REP MOVSW
        // The ROS loop that loads the CRTC: ES: MOV AH,[DI]; OUT DX,AX; INC DI; INC AL; LOOP.
        code[n]=8'hba;code[n+1]=8'hd4;code[n+2]=8'h03;n=n+3;                                           // MOV DX,03D4h
        code[n]=8'hbf;code[n+1]=8'h00;code[n+2]=8'h04;n=n+3;                                           // MOV DI,0400h
        code[n]=8'hb9;code[n+1]=8'h10;code[n+2]=8'h00;n=n+3;                                           // MOV CX,0010h
        code[n]=8'h33;code[n+1]=8'hc0;n=n+2;                                                           // XOR AX,AX
        code[n]=8'h26;code[n+1]=8'h8a;code[n+2]=8'h25;n=n+3;                                           // ES: MOV AH,[DI]
        code[n]=8'hef;code[n+1]=8'h47;code[n+2]=8'hfe;code[n+3]=8'hc0;n=n+4;                           // OUT DX,AX; INC DI; INC AL
        code[n]=8'he2;code[n+1]=8'hf7;code[n+2]=8'hfc;n=n+3;                                           // LOOP; CLD
        // The ROS probe: WAIT; FNINIT; WAIT; FNSTSW [0460h]; WAIT.
        code[n]=8'h9b;code[n+1]=8'hdb;code[n+2]=8'he3;code[n+3]=8'h9b;n=n+4;
        code[n]=8'hdd;code[n+1]=8'h3e;code[n+2]=8'h60;code[n+3]=8'h04;code[n+4]=8'h9b;n=n+5;
        code[n]=8'hc7;code[n+1]=8'h06;code[n+2]=8'hdf;code[n+3]=8'h01;code[n+4]=8'h5a;code[n+5]=8'ha5;n=n+6; // MOV WORD [01DFh],0A55Ah
        code[n]=8'hdb;code[n+1]=8'he3;n=n+2;                                                           // FNINIT
        code[n]=8'hb9;code[n+1]=8'h00;code[n+2]=8'h01;n=n+3;                                           // MOV CX,0100h
        code[n]=8'he2;code[n+1]=8'hfe;n=n+2;                                                           // LOOP $
        code[n]=8'hd9;code[n+1]=8'h3e;code[n+2]=8'hdf;code[n+3]=8'h01;n=n+4;                           // FNSTCW [01DFh]
        code[n]=8'hb9;code[n+1]=8'h00;code[n+2]=8'h01;n=n+3;                                           // MOV CX,0100h
        code[n]=8'he2;code[n+1]=8'hfe;n=n+2;                                                           // LOOP $
        code[n]=8'ha1;code[n+1]=8'hdf;code[n+2]=8'h01;n=n+3;                                           // MOV AX,[01DFh]
        code[n]=8'ha3;code[n+1]=8'h00;code[n+2]=8'h03;n=n+3;                                           // MOV [0300h],AX
        code[n]=8'hf4;n=n+1;                                                                           // HLT
        for(i=0;i<n;i=i+1)poke(BASE+20'h100+i[19:0],code[i]);
        // Vector 08h at 0000:0020 points to an IRET at 0000:0600.
        poke(20'h00020,8'h00);poke(20'h00021,8'h06);poke(20'h00022,8'h00);poke(20'h00023,8'h00);poke(20'h00600,8'hcf);
        repeat(40)@(posedge clk);
        cold_reset=0;
    end
    reg [15:0] control,copy;
    // Posted writes still drain to memory after HLT.
    integer settle=0;
    always @(posedge clk)if(halted && !cpu_reset)settle<=settle+1;
    always @(posedge clk)if(!cold_reset && clocks>100)begin
        if(unsupported)$fatal(1,"CPU stopped on an unsupported opcode");
        if(settle==400)begin
            control={peek(BASE+20'h1e0),peek(BASE+20'h1df)};copy={peek(BASE+20'h301),peek(BASE+20'h300)};
            $display("control=%04x copy=%04x ndp_reads=%0d ndp_writes=%0d dma=%0d ndp_waits=%0d interrupts=%0d clocks=%0d",control,copy,ndp_reads,ndp_writes,dma_cycles,ndp_waits,interrupts,clocks);
            if(!FITTED)begin
                if(ndp_reads!=0 || ndp_writes!=0)$fatal(1,"bus cycles from an empty socket");
                if(control!=16'ha55a || copy!=16'ha55a)$fatal(1,"memory changed with an empty socket");
            end else begin
                if((control & 16'h1fbf)!=16'h03bf)$fatal(1,"FNINIT/FNSTCW without WAIT: control word not stored");
                if(copy!=control)$fatal(1,"CPU read of the stored control word");
            end
            $display("PASS");$finish;
        end
        if(clocks>400000)$fatal(1,"timeout");
    end
endmodule
