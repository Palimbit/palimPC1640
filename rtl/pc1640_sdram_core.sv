// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// The PC1640 main board with its three-port SDR SDRAM controller.
// Cold reset initializes SDRAM; a warm motherboard reset preserves it.
// Board PLL, SDRAM clock/pad phase, pin assignments and host loader are external.
module pc1640_sdram_core #(parameter integer MEDIA_TIMEOUT_CLOCKS=262144,parameter bit FONT_CACHE=0,parameter bit EXPANSIONS=0,parameter bit OUTPUT_CONVERTER=0,parameter bit MEMORY96=0,parameter bit SCAN_GUARD=0,
    parameter bit COMPACT_EXECUTION_UNIT=0,parameter bit NDP_SOCKET=0,parameter bit BOARD_TIME=0)(
    input wire clk,memory_clk,cold_reset,warm_reset,run_enable,
    input wire ndp_fitted, // an 8087 in the socket that NDP_SOCKET builds
    input wire intr_pin,nmi_pin,test_pin,input wire [9:0] switches_on,
    input wire lightpen,lightpen_button_n,
    input wire expansion_io_check,
    input wire [3:0] dma_dreq,input wire dma_eop_n,
    output wire dma_dev_valid,input wire dma_dev_ready,output wire dma_dev_write,
    output wire [1:0] dma_dev_channel,output wire [7:0] dma_dev_wdata,
    input wire dma_dev_rsp_valid,output wire dma_dev_rsp_ready,input wire [7:0] dma_dev_rdata,input wire dma_dev_error,
    output wire [3:0] dma_dack_n,output wire dma_tc,dma_granted,dma_busy,dma_fault,
    output wire [31:0] dma_transfers,dma_io_operations,
    output wire pit_irq0,system_irq1,speaker,software_reset_active,
    output wire [31:0] pit_operations,system_operations,
    // Drive B: fdc_b_disabled, no drive on the cable; fdc_b_40_cylinders, a
    // 40-cylinder 360K drive instead of an 80-cylinder 720K one.
    input wire fdc_b_disabled,fdc_b_40_cylinders,
    input wire fdc_b_media_present,fdc_b_write_protected,fdc_a_8spt,fdc_a_10spt,fdc_a_single_sided,
    input wire hd_enabled,hd_rom_ready,adlib_enabled,speaker_enabled,ems_enabled,drive_sounds_enabled,video_fast,disk_fast,
    input wire [1:0] floppy_volume,hd_volume,
    input wire [31:0] hd_media_sectors,input wire [1:0] hd_drive_type,
    input wire hd_media_present,hd_write_protected,
    output wire [1:0] fdc_media_unit,
    output wire signed [15:0] audio_pcm,output wire audio_dac,
    input wire fdc_media_present,fdc_write_protected,
    // Settings file of the clock chip, unit 3 of the disk port: load is the pulse
    // of a mount and comes with a warm reset, which lasts until the file is read.
    input wire settings_load,settings_present,
    // Time of the board for the clock chip (BOARD_TIME), see palim_battery_rtc.
    input wire time_valid,output wire time_ready,input wire [2:0] time_index,input wire [7:0] time_data,output wire time_done,
    output wire fdc_media_valid,input wire fdc_media_ready,output wire fdc_media_write,
    output wire [31:0] fdc_media_lba,output wire [8:0] fdc_media_offset,output wire [7:0] fdc_media_wdata,output wire fdc_media_mark_deleted,
    input wire fdc_media_rsp_valid,output wire fdc_media_rsp_ready,input wire [7:0] fdc_media_rdata,input wire [2:0] fdc_media_error,input wire fdc_media_deleted,
    output wire fdc_irq6,fdc_drq2,output wire [5:0] fdc_dor,output wire [7:0] fdc_msr,
    output wire [31:0] fdc_io_operations,fdc_dma_bytes,fdc_media_operations,
    input wire keyboard_attached,keyboard_event_valid,output wire keyboard_event_ready,
    input wire [6:0] keyboard_event_code,input wire keyboard_event_pressed,
    input wire [5:0] keyboard_joystick,input wire [1:0] keyboard_mouse_buttons,
    input wire keyboard_external_clock,keyboard_external_data,
    output wire keyboard_clock_release,keyboard_data_release,keyboard_reset_qualified,
    output wire [31:0] keyboard_transmitted,keyboard_received,
    output wire [3:0] keyboard_queued,output wire keyboard_input_error,
    input wire mouse_x_step,mouse_x_positive,mouse_y_step,mouse_y_positive,
    output wire [7:0] mouse_x_count,mouse_y_count,output wire [31:0] mouse_operations,
    input wire [7:0] pic_irq_external,output wire pic_intr,
    output wire [31:0] pic_operations,pic_acknowledges,
    output wire [7:0] pic_irr,pic_isr,pic_imr,
    input wire parallel_busy,parallel_ack_n,parallel_paper_out,parallel_selected,parallel_error_n,
    input wire [3:0] parallel_control_asserted,input wire [2:0] parallel_link_value,
    output wire [7:0] parallel_data,output wire parallel_strobe_n,parallel_autofeed_n,parallel_init_n,parallel_select_n,parallel_irq7,
    output wire [31:0] parallel_operations,
    input wire uart_sin,uart_cts_n,uart_dsr_n,uart_ri_n,uart_dcd_n,
    output wire uart_sout,uart_dtr_n,uart_rts_n,uart_out1_n,uart_out2_n,uart_irq4,
    output wire [31:0] uart_operations,uart_transmitted,uart_received,
    input wire rtc_seed_valid,output wire rtc_seed_ready,input wire [5:0] rtc_seed_address,input wire [7:0] rtc_seed_data,
    output wire [7:0] rtc_image_data,
    output wire rtc_irq2,rtc_uip,output wire [31:0] rtc_operations,rtc_updates,
    input wire load_valid,load_write,output wire load_ready,
    input wire [17:0] load_address,input wire [31:0] load_wdata,input wire [3:0] load_be,
    output wire load_rsp_valid,input wire load_rsp_ready,output wire [31:0] load_rdata,
    output wire x_valid,input wire x_ready,output wire x_write,
    output wire [15:0] x_address,output wire [7:0] x_wdata,
    input wire x_rsp_valid,output wire x_rsp_ready,input wire [7:0] x_rdata,input wire x_error,
    output wire cpu_clk,cpu_reset,retired,halted,unsupported,
    output wire [7:0] unsupported_opcode,output wire [223:0] architectural_state,
    output wire fault,output wire [19:0] fault_address,
    output wire [31:0] cycles_completed,bytes_completed,io_pulses,
    output wire bridge_idle,output wire [3:0] bridge_state,
    output wire video_ce,hsync_n,vsync_n,csync_n,tv_blank,video_window,
    output wire video_irgb200,video_mono,
    output wire [11:0] video_width,video_height,
    input wire cap_valid,cap_urgent,output wire cap_ready,input wire [22:0] cap_address,
    input wire [3:0] cap_words,input wire [31:0] cap_data,input wire [3:0] cap_mask,output wire cap_take,cap_done,
    input wire out_valid,output wire out_ready,input wire [22:0] out_address,input wire [3:0] out_words,
    output wire out_data_valid,out_done,output wire [31:0] out_data,
    output wire [5:0] red,green,blue,
    output wire [9:0] hpos,output wire [8:0] vpos,
    output wire [5:0] mode_control,colour_select,output wire [3:0] border,
    output wire [7:0] glyph_character,output wire [2:0] glyph_row,output wire [7:0] glyph_bits,
    output wire pixel_active,output wire [3:0] pixel_irgb,
    output wire underflow,deadline_missed,word_miss,
    output wire vdu_io_read,vdu_io_write,output wire [15:0] vdu_io_address,
    output wire [7:0] vdu_io_data,vdu_io_rdata,output wire vdu_io_owned,
    output wire [39:0] iga_seq,output wire [71:0] iga_gfx,
    output wire [159:0] iga_attr,output wire [199:0] iga_crtc,
    output wire [7:0] iga_misc,iga_ext,iga_color,iga_mono,
    output wire video_irq,
    output wire observed_io_response,output wire [7:0] observed_io_rdata,
    output wire initialized,
    output wire [12:0] sd_address,output wire [1:0] sd_bank,
    output wire sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,
    output wire [1:0] sd_dqm,output wire [15:0] dq_o,output wire dq_oe,input wire [15:0] dq_i
);
    wire [2:0] memory_valid,memory_ready,memory_write,memory_rsp_valid,memory_rsp_ready;
    wire [68:0] memory_address;wire [95:0] memory_wdata,memory_rdata;wire [11:0] memory_be;
    pc1640_core #(.MEDIA_TIMEOUT_CLOCKS(MEDIA_TIMEOUT_CLOCKS),.FONT_CACHE(FONT_CACHE),.EXPANSIONS(EXPANSIONS),.COMPACT_EXECUTION_UNIT(COMPACT_EXECUTION_UNIT),.NDP_SOCKET(NDP_SOCKET),.BOARD_TIME(BOARD_TIME)) machine(.*);
    generate if(OUTPUT_CONVERTER)begin:with_output
    pc1640_sdram_output_bus #(.CLOCK_MHZ(48),.MEMORY96(MEMORY96),.SCAN_GUARD(SCAN_GUARD)) memory_controller(
        .clk(clk),.memory_clk(memory_clk),.cold_reset(cold_reset),.req_valid(memory_valid),.req_ready(memory_ready),.req_write(memory_write),
        .req_address(memory_address),.req_wdata(memory_wdata),.req_byte_enable(memory_be),
        .rsp_valid(memory_rsp_valid),.rsp_ready(memory_rsp_ready),.rsp_rdata(memory_rdata),.initialized(initialized),
        .cap_valid(cap_valid),.cap_urgent(cap_urgent),.cap_ready(cap_ready),.cap_address(cap_address),.cap_words(cap_words),.cap_data(cap_data),.cap_mask(cap_mask),.cap_take(cap_take),.cap_done(cap_done),
        .out_valid(out_valid),.out_ready(out_ready),.out_address(out_address),.out_words(out_words),.out_data_valid(out_data_valid),.out_done(out_done),.out_data(out_data),
        .sd_address(sd_address),.sd_bank(sd_bank),.sd_cs_n(sd_cs_n),.sd_ras_n(sd_ras_n),.sd_cas_n(sd_cas_n),.sd_we_n(sd_we_n),
        .sd_cke(sd_cke),.sd_dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
    end else begin:without_output
    assign cap_ready=0;assign cap_take=0;assign cap_done=0;assign out_ready=0;assign out_data_valid=0;assign out_done=0;assign out_data=0;
    pc1640_sdram_multiport #(.CLOCK_MHZ(48)) memory_controller(
        .clk(clk),.cold_reset(cold_reset),.req_valid(memory_valid),.req_ready(memory_ready),.req_write(memory_write),
        .req_address(memory_address),.req_wdata(memory_wdata),.req_byte_enable(memory_be),
        .rsp_valid(memory_rsp_valid),.rsp_ready(memory_rsp_ready),.rsp_rdata(memory_rdata),.initialized(initialized),
        .sd_address(sd_address),.sd_bank(sd_bank),.sd_cs_n(sd_cs_n),.sd_ras_n(sd_ras_n),.sd_cas_n(sd_cas_n),.sd_we_n(sd_we_n),
        .sd_cke(sd_cke),.sd_dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
    end endgenerate
endmodule
