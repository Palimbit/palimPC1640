// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// 8086 maximum-mode bus cycles, decoded from the CPU pins (ALE, S2:S0, 8288
// commands) into 48 MHz service transactions. The CPU clock is the service
// clock divided by 6 and must be derived from it (see pc1640_core).
// ALE/address and command/data are captured after one full service period;
// replies remain stable through READY and command release. An optional
// READY holdoff keeps video memory cycles to a minimum length.
// Backend replies drain while only CPU READY waits.
// This is not a clock-domain crossing for an unrelated external 8086 clock.
module pc1640_cpu_bus48 #(parameter bit NATIVE_WORDS=1,EARLY_NATIVE_PROBE=1,EARLY_NATIVE_WRITE=1,EARLY_NATIVE_READ=1,POSTED_NATIVE_WRITES=1,ALE_NATIVE_READ=1,parameter integer VIDEO_MIN_SERVICE=144)(
    input wire clk,cold_reset,abort,
    // Video memory speed: 0 holds READY for at least VIDEO_MIN_SERVICE
    // clocks from ALE on an A0000-BFFFF cycle; 1 leaves READY to the reply.
    input wire video_fast,
    input wire iga_enabled,foreign_fonts,hd_rom_enabled,
    input wire ems_enable,input wire [31:0] ems_pages,
    input wire ale,input wire [2:0] bus_status,input wire [15:0] ad_out,input wire [3:0] a_out,
    input wire bhe_n,mrdc_n,mwtc_n,amwc_n,iorc_n,iowc_n,inta_n,
    output wire ready,output reg [15:0] ad_in,
    output wire idle,output reg fault,output reg [19:0] fault_address,
    output wire v_valid,input wire v_ready,output wire v_write,
    output wire [19:0] v_address,output wire [7:0] v_wdata,
    input wire v_rsp_valid,output wire v_rsp_ready,input wire [7:0] v_rdata,input wire v_error,
    output wire io_write,io_read,output wire [15:0] io_address,output wire [7:0] io_wdata,
    output wire m_valid,input wire m_ready,output wire m_write,m_probe,m_code,m_ale_event,
    output wire [22:0] m_address,output wire [31:0] m_wdata,output wire [3:0] m_be,
    input wire m_rsp_valid,m_rsp_cached,output wire m_rsp_ready,input wire [31:0] m_rdata,
    output wire x_valid,input wire x_ready,output wire x_write,
    output wire [15:0] x_address,output wire [7:0] x_wdata,
    input wire x_rsp_valid,output wire x_rsp_ready,input wire [7:0] x_rdata,input wire x_error,
    output wire a_valid,input wire a_ready,input wire a_rsp_valid,output wire a_rsp_ready,
    input wire [7:0] a_rdata,input wire a_error,output wire inta_end,
    output reg [31:0] cycles_completed,bytes_completed,io_pulses,
    output wire [3:0] state_probe
);
    /* verilator lint_off UNUSEDPARAM */ localparam [3:0] IDLE=0,DECODE=1,VREQ=2,VWAIT=3,MREQ=4,MWAIT=5,IOPULSE=6,XREQ=7,XWAIT=8,END=9,AREQ=10,AWAIT=11, /* verilator lint_on UNUSEDPARAM */ // state 6 is not entered; the name keeps the encoding of the others
      PROBE_REQ=12,PROBE_WAIT=13,PROBE_HIT=14,PROBE_MISS=15;
    reg [3:0] state;
    reg last_ale,have_address,reply;
    reg [19:0] latched_address,base;
    reg [1:0] latched_lanes,remaining;
    reg lane,write_cycle,io_cycle,inta_cycle;
    reg [15:0] data;
    reg ems_cycle;reg [6:0] ems_page;reg packed_cycle;
    reg code_cycle;reg early_read_cycle;reg [8:0] video_delay;
    wire ems_memory=ems_enable && byte_address[19:16]==4'hd;
    wire [7:0] selected_ems_page=ems_pages[byte_address[15:14]*8+:8];
    // AMWC makes RAM write data available one T-state before MWTC. The
    // write is acknowledged only after data and parity complete.
    // AMWC stays active through MWTC; retain the same command until T4 ends.
    wire early_ram_write=EARLY_NATIVE_WRITE && latched_address<20'ha0000 && !amwc_n;
    wire [2:0] command=!mrdc_n?3'd1:!iorc_n?3'd2:(!mwtc_n || early_ram_write)?3'd3:!iowc_n?3'd4:!inta_n?3'd5:3'd0;
    wire [19:0] byte_address=base+{19'b0,lane};
    wire [7:0] byte_data=lane ? data[15:8]:data[7:0];
    // 640 KiB RAM, IGA ROM window and the 16 KiB system ROS, mirrored.
    wire video_memory=byte_address>=20'ha0000 && byte_address<=20'hbffff;
    wire iga_rom=iga_enabled && byte_address>=20'hc0000 && byte_address<(foreign_fonts ? 20'hc8000:20'hc4000);
    wire hd_rom=hd_rom_enabled && byte_address>=20'hc8000 && byte_address<20'hc9000;
    wire system_memory=hd_rom || byte_address<20'ha0000 || byte_address>=20'hf0000 || iga_rom;
    wire native_word=NATIVE_WORDS && remaining==2'b11 && !lane && (byte_address<20'ha0000 || byte_address>=20'hf0000);
    // S2:S0 at ALE (T1). Only RAM/ROS cache hits give early READY; misses
    // and all device windows wait for the command.
    wire probe_candidate=EARLY_NATIVE_PROBE && have_address &&
      (bus_status==4 || bus_status==5) && (latched_address<20'ha0000 || latched_address>=20'hf0000);
    wire readonly_memory=byte_address>=20'hc0000;
    /* verilator lint_off UNUSEDSIGNAL */ wire [19:0] mapped_address=byte_address>=20'hf0000 ? {6'b111111,byte_address[13:0]}:byte_address; /* verilator lint_on UNUSEDSIGNAL */ // the memory request is by word
    assign state_probe=state;
    assign m_ale_event=ale && !last_ale;
    assign idle=(state==IDLE || state==END) && q_empty && !posting && !outstanding && !ale_read;
    assign ready=!abort && !cold_reset && (posting ? (captured || reserved) : (q_empty && reply && video_delay==0));
    assign v_valid=state==VREQ && !abort && !cold_reset;
    assign v_write=write_cycle;assign v_address=byte_address;assign v_wdata=byte_data;
    assign v_rsp_ready=state==VWAIT && !cold_reset;
    assign io_write=state==XREQ && x_ready && write_cycle && !abort && !cold_reset;
    assign io_read=state==XREQ && x_ready && !write_cycle && !abort && !cold_reset;
    assign io_address=byte_address[15:0];assign io_wdata=byte_data;
    wire l_m_valid=(state==MREQ || state==PROBE_REQ || ale_read) && !abort && !cold_reset;
    wire l_m_probe=!ale_read && state==PROBE_REQ && !early_read_cycle;
    wire [22:0] l_m_address=ale_read ? {5'b0,a_out,ad_out[15:2]}:ems_cycle ? {4'b0010,ems_page,byte_address[13:2]}:{5'b0,mapped_address[19:2]};
    wire [31:0] l_m_wdata=ale_read ? 32'b0:packed_cycle ? {2{data}}:{4{byte_data}};
    wire [3:0] l_m_be=ale_read ? ({2'b0,pin_lanes}<<(ad_out[1]*2)):packed_cycle ? (4'b0011<<byte_address[1:0]):(4'b0001<<byte_address[1:0]);
    wire l_rsp_ready=(state==MWAIT || state==PROBE_WAIT) && !cold_reset;
    /* verilator lint_off UNUSEDSIGNAL */ wire q_empty,q_ready,q_valid,q_rsp_ready;wire [1:0] q_occupancy; /* verilator lint_on UNUSEDSIGNAL */ // queue depth, a probe output of the posted queue
    wire [22:0] q_address;wire [31:0] q_data;wire [3:0] q_be;
    /* verilator lint_off UNUSEDSIGNAL */ reg posting,captured,reserved;reg [19:0] posted_address;reg [1:0] posted_lanes; /* verilator lint_on UNUSEDSIGNAL */ // bit 0 is carried by posted_lanes
    reg outstanding,queue_owner;
    wire posted_candidate=POSTED_NATIVE_WRITES && NATIVE_WORDS && bus_status==6 && {a_out,ad_out}<20'ha0000;
    wire capture=posting && !captured && !amwc_n && !abort && !cold_reset;
    wire take=capture && q_ready;
    wire legacy_allow=q_empty && !posting;
    wire [1:0] pin_lanes={!bhe_n,!ad_out[0]};
    // RAM reads start from the address/status pins at ALE (T1), only with no
    // queued or in-flight store, command or earlier transaction. The request
    // is accepted on this edge, or held in PROBE_REQ under backpressure.
    // Device and ROS cycles take the command path.
    wire ale_read=ALE_NATIVE_READ && NATIVE_WORDS && EARLY_NATIVE_PROBE && EARLY_NATIVE_READ &&
      ale && !last_ale && a_out<4'ha && pin_lanes!=0 && (bus_status==4 || bus_status==5) &&
      (state==IDLE || state==END) && command==0 && legacy_allow && !outstanding && !q_valid && !abort && !cold_reset;
    wire l_m_ready=m_ready && !outstanding && !q_valid;
    wire l_rsp_valid=m_rsp_valid && (!POSTED_NATIVE_WRITES || (outstanding && !queue_owner));
    assign m_valid=!outstanding && (q_valid || l_m_valid);
    assign m_probe=!q_valid && l_m_probe;
    assign m_code=!q_valid && (ale_read ? bus_status==4:l_m_valid && !write_cycle && code_cycle);
    assign m_write=q_valid ? 1'b1:ale_read ? 1'b0:write_cycle;
    assign m_address=q_valid ? q_address:l_m_address;
    assign m_wdata=q_valid ? q_data:l_m_wdata;
    assign m_be=q_valid ? q_be:l_m_be;
    assign m_rsp_ready=POSTED_NATIVE_WRITES ? (outstanding && (queue_owner ? q_rsp_ready:l_rsp_ready)):l_rsp_ready;
    // CPU stores to RAM only. Accepted data survives warm abort and drains
    // before any later CPU operation or DMA/loader handover.
    generate if(POSTED_NATIVE_WRITES)begin:posted
      pc1640_posted_writes writes(.clk(clk),.cold_reset(cold_reset),.inhibit(abort),
        .req_valid(capture),.req_ready(q_ready),.req_address({5'b0,posted_address[19:2]}),
        .req_data({2{ad_out}}),.req_be({2'b0,posted_lanes}<<(posted_address[1]*2)),
        .m_valid(q_valid),.m_ready(m_ready && !outstanding),.m_address(q_address),.m_data(q_data),.m_be(q_be),
        .m_rsp_valid(m_rsp_valid && outstanding && queue_owner),.m_rsp_ready(q_rsp_ready),.empty(q_empty),.occupancy(q_occupancy));
      always @(posedge clk)begin
        if(cold_reset)begin posting<=0;captured<=0;reserved<=0;posted_address<=0;posted_lanes<=0;outstanding<=0;queue_owner<=0;end
        else begin
          if(m_valid && m_ready)begin outstanding<=1;queue_owner<=q_valid;end
          if(m_rsp_valid && m_rsp_ready)outstanding<=0;
          if(ale && !last_ale)begin
            posting<=posted_candidate;captured<=0;reserved<=posted_candidate && q_ready;
            posted_address<={a_out,ad_out};posted_lanes<={!bhe_n,!ad_out[0]};
          end
          if(posting && !captured && !reserved && q_ready && !abort)reserved<=1;
          if(take)begin captured<=1;reserved<=0;end
          if(posting && captured && amwc_n && mwtc_n)begin posting<=0;captured<=0;reserved<=0;end
          if(abort)begin posting<=0;captured<=0;reserved<=0;end
        end
      end
    end else begin:unposted
      assign q_empty=1'b1;assign q_ready=0;assign q_valid=0;assign q_rsp_ready=0;assign q_occupancy=0;
      assign q_address=0;assign q_data=0;assign q_be=0;
      assign posting=0;assign captured=0;assign reserved=0;assign posted_address=0;assign posted_lanes=0;assign outstanding=0;assign queue_owner=0;
    end endgenerate
    assign x_valid=state==XREQ && !abort && !cold_reset;
    assign x_write=write_cycle;assign x_address=byte_address[15:0];assign x_wdata=byte_data;
    assign x_rsp_ready=state==XWAIT && !cold_reset;
    assign a_valid=state==AREQ && !abort && !cold_reset;
    assign a_rsp_ready=state==AWAIT && !cold_reset;
    assign inta_end=state==END && inta_cycle && command==0;
    task automatic finish_byte(input [7:0] value,input error);
        reg [1:0] rest;
        begin
            rest=remaining & ~(2'b01<<lane);remaining<=rest;
            if(!write_cycle)ad_in[lane*8 +:8]<=value;
            if(error)begin fault<=1;fault_address<=byte_address;end
            bytes_completed<=bytes_completed+1'b1;
            if(rest!=0)begin lane<=rest[0]?1'b0:1'b1;state<=DECODE;end
            else begin reply<=1;state<=END;cycles_completed<=cycles_completed+1'b1;end
        end
    endtask
    always @(posedge clk) begin
        if(cold_reset)begin
            state<=IDLE;last_ale<=0;have_address<=0;reply<=0;ad_in<=16'hffff;
            latched_address<=0;latched_lanes<=0;base<=0;remaining<=0;lane<=0;
            write_cycle<=0;io_cycle<=0;inta_cycle<=0;data<=0;fault<=0;fault_address<=0;
            cycles_completed<=0;bytes_completed<=0;io_pulses<=0;ems_cycle<=0;ems_page<=0;packed_cycle<=0;early_read_cycle<=0;video_delay<=0;code_cycle<=0;
        end else begin
            last_ale<=ale;
            if(abort)fault<=0; // a reset of the machine clears the notice
            if(video_delay!=0)video_delay<=video_delay-1'b1;
            if(abort)video_delay<=0;
            if(ale && !last_ale)begin
                latched_address<={a_out,ad_out};latched_lanes<={!bhe_n,!ad_out[0]};
                code_cycle<=bus_status==4;
                video_delay<=(!abort && !video_fast && {a_out,ad_out}>=20'ha0000 && {a_out,ad_out}<20'hc0000 &&
                    (bus_status==4 || bus_status==5 || bus_status==6)) ? 9'(VIDEO_MIN_SERVICE):9'd0;
                have_address<=!posted_candidate;reply<=0;
            end
            if(take)begin cycles_completed<=cycles_completed+1'b1;bytes_completed<=bytes_completed+posted_lanes[0]+posted_lanes[1];end
            if(abort)reply<=0;
            case(state)
                IDLE:if(abort)have_address<=0;
                    else if(!legacy_allow)begin end
                    else if(command!=0)begin
                        if(command==5)begin
                            base<=0;remaining<=1;lane<=0;write_cycle<=0;io_cycle<=0;inta_cycle<=1;
                            ad_in<=16'hffff;state<=AREQ;have_address<=0;
                        end else if(!have_address)begin
                            fault<=1;fault_address<=latched_address;ad_in<=16'hffff;reply<=1;state<=END;
                        end else begin
                            inta_cycle<=0;base<=latched_address & 20'hffffe;remaining<=latched_lanes;
                            lane<=latched_lanes[0]?1'b0:1'b1;data<=ad_out;
                            write_cycle<=command==3 || command==4;io_cycle<=command==2 || command==4;
                            ad_in<=16'hffff;state<=DECODE;have_address<=0;
                        end
                    end else if(probe_candidate)begin
                        base<=latched_address & 20'hffffe;remaining<=latched_lanes;
                        lane<=latched_lanes[0]?1'b0:1'b1;data<=0;
                        packed_cycle<=NATIVE_WORDS && latched_lanes==2'b11;
                        early_read_cycle<=EARLY_NATIVE_READ && latched_address<20'ha0000;
                        write_cycle<=0;io_cycle<=0;inta_cycle<=0;ems_cycle<=0;
                        ad_in<=16'hffff;have_address<=0;state<=PROBE_REQ;
                    end
                DECODE:begin ems_cycle<=0;packed_cycle<=0;if(abort)state<=END;
                    else if(io_cycle)begin
                        state<=XREQ;
                    end
                    
                    else if(ems_memory)begin
                        if(selected_ems_page[7])finish_byte(8'hff,1'b0);
                        else begin ems_cycle<=1;ems_page<=selected_ems_page[6:0];state<=MREQ;end
                    end
                    else if(video_memory)state<=VREQ;
                    else if(system_memory && !(write_cycle && readonly_memory))begin packed_cycle<=native_word;state<=MREQ;end
                    else finish_byte(8'hff,1'b0);end
                VREQ:if(abort)state<=END;else if(v_ready)state<=VWAIT;
                VWAIT:if(v_rsp_valid)begin if(abort)state<=END;else finish_byte(v_rdata,v_error);end
                MREQ:if(abort)state<=END;else if(l_m_ready)state<=MWAIT;
                MWAIT:if(l_rsp_valid)begin
                    if(abort)state<=END;
                    else if(packed_cycle)begin
                        if(!write_cycle)ad_in<=m_rdata[byte_address[1]*16 +:16];
                        remaining<=0;bytes_completed<=bytes_completed+32'd2;
                        reply<=1;state<=END;cycles_completed<=cycles_completed+1'b1;
                    end else finish_byte(m_rdata[byte_address[1:0]*8 +:8],1'b0);
                end
                PROBE_REQ:if(abort)state<=END;else if(l_m_ready)state<=PROBE_WAIT;
                PROBE_WAIT:if(l_rsp_valid)begin
                    if(abort)state<=END;
                    else if((m_rsp_cached || early_read_cycle) && (packed_cycle || remaining!=2'b11))begin
                        if(packed_cycle)ad_in<=m_rdata[byte_address[1]*16 +:16];
                        else ad_in[lane*8+:8]<=m_rdata[byte_address[1:0]*8+:8];
                        reply<=1;state<=PROBE_HIT;
                    end else state<=PROBE_MISS;
                end
                PROBE_HIT:if(abort)state<=END;
                    else if(command==1)begin
                        cycles_completed<=cycles_completed+1'b1;
                        bytes_completed<=bytes_completed+(packed_cycle ? 2:1);
                        remaining<=0;state<=END;
                    end else if(command!=0)begin fault<=1;fault_address<=base;state<=END;end
                PROBE_MISS:if(abort)state<=END;
                    else if(command==1)state<=MREQ;
                    else if(command!=0)begin fault<=1;fault_address<=base;reply<=1;state<=END;end
                XREQ:if(abort)state<=END;else if(x_ready)begin state<=XWAIT;io_pulses<=io_pulses+1'b1;end
                XWAIT:if(x_rsp_valid)begin if(abort)state<=END;else finish_byte(x_rdata,x_error);end
                AREQ:if(abort)state<=END;else if(a_ready)state<=AWAIT;
                AWAIT:if(a_rsp_valid)begin if(abort)state<=END;else finish_byte(a_rdata,a_error);end
                END:if(command==0)begin state<=IDLE;reply<=0;end
                default:state<=IDLE;
            endcase
            if(ale_read)begin
                base<={a_out,ad_out[15:1],1'b0};remaining<=pin_lanes;
                lane<=pin_lanes[0]?1'b0:1'b1;data<=0;packed_cycle<=pin_lanes==2'b11;
                early_read_cycle<=1;write_cycle<=0;io_cycle<=0;inta_cycle<=0;ems_cycle<=0;
                ad_in<=16'hffff;have_address<=0;state<=l_m_ready ? PROBE_WAIT:PROBE_REQ;
            end
        end
    end
`ifndef SYNTHESIS
    always @(posedge clk)if(!cold_reset)begin
        if(POSTED_NATIVE_WRITES && !abort && posting && reserved && !captured && !q_ready)$fatal(1,"reserved native write credit lost");
        if(unsigned'(!mrdc_n)+unsigned'(!mwtc_n)+unsigned'(!iorc_n)+unsigned'(!iowc_n)+unsigned'(!inta_n)>1)
            $fatal(1,"overlapping CPU physical commands");
        if(ale && !last_ale && state!=IDLE && state!=END)$fatal(1,"ALE while previous CPU transaction pending");
    end
`endif
endmodule
