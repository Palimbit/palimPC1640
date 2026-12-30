// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// SiDi board service: host interface, menu options, the PC1640 main board
// with its SDRAM controller, and the video output with its OSD. The ROM file
// is the 16 KiB ROS followed by the 32 KiB IGA ROM. The SiDi builds the
// compact 8086 execution unit, which needs less area.
module pc1640_sidi_service #(parameter bit FONT_CACHE=0,parameter bit OUTPUT_CONVERTER=0,parameter bit MEMORY96=0,parameter bit SCAN_GUARD=0,parameter bit BOARD_TIME=1)(
 input wire clk,memory_clk,cold_reset,
 input wire video_clk,video_reset,vga,output wire physical_tv,output wire separate_hsync,
 input wire spi_sck,spi_mosi,spi_ss2_n,spi_ss3_n,spi_ss4_n,output wire spi_miso,
 input wire uart_sin,output wire uart_sout,
 output wire speaker,audio_dac,output wire signed [15:0] audio_pcm,output wire video_ce,hsync_n,vsync_n,csync_n,tv_blank,
 output wire [5:0] red,green,blue,
 output wire bios_ready,management_error,fdc_media_present,cpu_reset,fault,halted,video_error,initialized,
 output wire [12:0] sd_address,output wire [1:0] sd_bank,
 output wire sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,output wire [1:0] sd_dqm,
 output wire [15:0] dq_o,output wire dq_oe,input wire [15:0] dq_i
);
 wire run_enable,warm_reset,settings_load,write_protected;
 /* verilator lint_off UNUSEDSIGNAL */ wire [31:0] menu_status; /* verilator lint_on UNUSEDSIGNAL */ // bits 16 and 19 are read by the manager; 21:20 are reserved; 31:29 are not menu options
 wire board_bus_idle,board_dma_busy;
 wire floppy_b_disabled,floppy_b_40,ems_enabled,video_fast;wire [2:0] board_links;wire [9:0] board_switches;
 pc1640_menu_board board_options(.clk(clk),.reset(cold_reset),.cpu_reset(cpu_reset && board_bus_idle && !board_dma_busy),.requested(menu_status[15:0]),.drive_b(menu_status[28:27]),
  .hd_enabled(hd_enabled),.floppy_b_disabled(floppy_b_disabled),.floppy_b_40(floppy_b_40),.ems_enabled(ems_enabled),.video_fast(video_fast),.links(board_links),.switches_on(board_switches),.applied());
 wire load_valid,load_write,load_ready,load_rsp_valid,load_rsp_ready;
 wire [17:0] load_address;wire [31:0] load_wdata,load_rdata;wire [3:0] load_be;
 wire rtc_seed_valid,rtc_seed_ready;wire [5:0] rtc_seed_address;wire [7:0] rtc_seed_data;
 wire media_valid,media_ready,media_write,media_rsp_valid,media_rsp_ready,media_deleted,media_mark_deleted;
 wire [31:0] media_lba;wire [1:0] media_unit;
 /* verilator lint_off UNUSEDSIGNAL */ wire [3:0] mounted_units,unit_write_protected;wire a_8spt,a_10spt,a_single_sided,b_image_40,hd_rom_ready,hd_enabled,adlib_enabled,speaker_enabled; /* verilator lint_on UNUSEDSIGNAL */ // unit 0 reaches the floppy controller through fdc_media_present and write_protected
 wire [31:0] hd_sectors;wire [1:0] hd_type;wire [8:0] media_offset;wire [7:0] media_wdata,media_rdata;wire [2:0] media_error;
 wire keyboard_event_valid,keyboard_event_ready,keyboard_event_pressed;
 wire [6:0] keyboard_event_code;wire [5:0] keyboard_joystick;wire [1:0] keyboard_mouse_buttons;
 wire mouse_x_step,mouse_x_positive,mouse_y_step,mouse_y_positive;
 wire osd_enabled,osd_write;wire [10:0] osd_address;wire [7:0] osd_data;
 wire time_valid,time_ready;wire [2:0] time_index;wire [7:0] time_data;
 pc1640_sidi_manager manager(.machine_reset(cpu_reset),
  .time_valid(time_valid),.time_ready(time_ready),.time_index(time_index),.time_data(time_data),
  .clk(clk),.reset(cold_reset),.sck(spi_sck),.mosi(spi_mosi),
  .ss_data_n(spi_ss2_n),.ss_osd_n(spi_ss3_n),.ss_user_n(spi_ss4_n),.miso(spi_miso),
  .run_enable(run_enable),.warm_reset(warm_reset),.settings_load(settings_load),.bios_ready(bios_ready),.physical_tv(physical_tv),
  .media_present(fdc_media_present),.write_protected(write_protected),.management_error(management_error),
  .mounted_units(mounted_units),.unit_write_protected(unit_write_protected),.floppy_a_8spt(a_8spt),.floppy_a_10spt(a_10spt),.floppy_a_single_sided(a_single_sided),.floppy_b_image_40(b_image_40),.hd_media_sectors(hd_sectors),.hd_drive_type(hd_type),
  .menu_status(menu_status),.hd_rom_ready(hd_rom_ready),.hd_enabled(),.adlib_enabled(adlib_enabled),.speaker_enabled(speaker_enabled),
  .load_valid(load_valid),.load_write(load_write),.load_ready(load_ready),.load_address(load_address),
  .load_wdata(load_wdata),.load_be(load_be),.load_rsp_valid(load_rsp_valid),.load_rsp_ready(load_rsp_ready),.load_rdata(load_rdata),
  .rtc_seed_valid(rtc_seed_valid),.rtc_seed_ready(rtc_seed_ready),.rtc_seed_address(rtc_seed_address),.rtc_seed_data(rtc_seed_data),
  .media_valid(media_valid),.media_ready(media_ready),.media_write(media_write),.media_unit(media_unit),.media_lba(media_lba),
  .media_offset(media_offset),.media_wdata(media_wdata),.media_mark_deleted(media_mark_deleted),
  .media_rsp_valid(media_rsp_valid),.media_rsp_ready(media_rsp_ready),.media_rdata(media_rdata),.media_error(media_error),.media_deleted(media_deleted),
  .osd_enabled(osd_enabled),.osd_write(osd_write),.osd_address(osd_address),.osd_data(osd_data),
  .bios_crc(),.bios_bytes(),.arm_read(),.arm_write(),.arm_unit(),.arm_lba(),
  .keyboard_event_valid(keyboard_event_valid),.keyboard_event_ready(keyboard_event_ready),
  .keyboard_event_code(keyboard_event_code),.keyboard_event_pressed(keyboard_event_pressed),
  .keyboard_joystick(keyboard_joystick),.keyboard_mouse_buttons(keyboard_mouse_buttons),
  .mouse_x_step(mouse_x_step),.mouse_x_positive(mouse_x_positive),.mouse_y_step(mouse_y_step),.mouse_y_positive(mouse_y_positive));
 wire x_valid,x_ready,x_rsp_ready;reg x_reply;
 wire dma_dev_valid,dma_dev_rsp_ready;reg dma_reply;
 assign x_ready=!x_reply;
 always @(posedge clk)begin
  if(cold_reset)begin x_reply<=0;dma_reply<=0;end
  else begin
   if(x_reply && x_rsp_ready)x_reply<=0;
   if(x_valid && x_ready)x_reply<=1;
   if(dma_reply && dma_dev_rsp_ready)dma_reply<=0;
   if(dma_dev_valid && !dma_reply)dma_reply<=1;
  end
 end
 /* verilator lint_off UNUSEDSIGNAL */ wire raw_ce,raw_hs,raw_vs,raw_cs,raw_blank,pixel_active,underflow,deadline_missed,word_miss; /* verilator lint_on UNUSEDSIGNAL */ // raw_blank and pixel_active are read only without the output converter
 wire [5:0] raw_r,raw_g,raw_b;wire [9:0] hpos;wire [8:0] vpos;
 wire video_window,video_irgb200,video_mono;wire [11:0] video_width,video_height;
 wire cap_valid,cap_urgent,cap_ready,cap_take,cap_done,out_valid,out_ready,out_data_valid,out_done;
 wire [22:0] cap_address,out_address;wire [3:0] cap_words,cap_mask,out_words;wire [31:0] cap_data,out_data;
 // The disk controllers report an error when a sector takes more than 2 s; the
 // disk module keeps waiting for it. A host transport bound, not 765 timing.
 pc1640_sdram_core #(.MEDIA_TIMEOUT_CLOCKS(96000000),.FONT_CACHE(FONT_CACHE),.EXPANSIONS(1),.OUTPUT_CONVERTER(OUTPUT_CONVERTER),.MEMORY96(MEMORY96),.SCAN_GUARD(SCAN_GUARD),.COMPACT_EXECUTION_UNIT(1),.BOARD_TIME(BOARD_TIME)) machine(.ndp_fitted(1'b0),
  .clk(clk),.memory_clk(memory_clk),.cold_reset(cold_reset),.warm_reset(warm_reset),.run_enable(run_enable && initialized),
  .intr_pin(1'b0),.nmi_pin(1'b0),.test_pin(1'b0),.switches_on(board_switches),
  .lightpen(1'b0),.lightpen_button_n(1'b1),.expansion_io_check(1'b0),
  .bridge_idle(board_bus_idle),.dma_busy(board_dma_busy),.dma_dreq(4'b0),.dma_eop_n(1'b1),.dma_dev_valid(dma_dev_valid),.dma_dev_ready(!dma_reply),
  .dma_dev_rsp_valid(dma_reply),.dma_dev_rsp_ready(dma_dev_rsp_ready),.dma_dev_rdata(8'hff),.dma_dev_error(1'b1),
  .fdc_media_present(fdc_media_present),.fdc_write_protected(write_protected),
  // Drive B's medium is present only when a drive is fitted and the image
  // is of the drive's own type.
  .fdc_b_disabled(floppy_b_disabled),.fdc_b_40_cylinders(floppy_b_40),.fdc_b_media_present(mounted_units[1] && !floppy_b_disabled && b_image_40==floppy_b_40),.fdc_b_write_protected(unit_write_protected[1]),.fdc_a_8spt(a_8spt),.fdc_a_10spt(a_10spt),.fdc_a_single_sided(a_single_sided),
  .ems_enabled(ems_enabled),.hd_enabled(hd_enabled),.hd_rom_ready(hd_rom_ready),.adlib_enabled(adlib_enabled),.speaker_enabled(speaker_enabled),.drive_sounds_enabled(menu_status[4]),
  .video_fast(video_fast),.disk_fast(menu_status[26]),.floppy_volume({menu_status[22],menu_status[23]}),.hd_volume({menu_status[24],menu_status[25]}),
  .hd_media_present(mounted_units[2]),.hd_write_protected(unit_write_protected[2]),.hd_media_sectors(hd_sectors),.hd_drive_type(hd_type),
  .settings_load(settings_load),.settings_present(mounted_units[3]),
  .time_valid(time_valid),.time_ready(time_ready),.time_index(time_index),.time_data(time_data),.time_done(),
  .fdc_media_unit(media_unit),.audio_pcm(audio_pcm),.audio_dac(audio_dac),
  .fdc_media_valid(media_valid),.fdc_media_ready(media_ready),.fdc_media_write(media_write),
  .fdc_media_lba(media_lba),.fdc_media_offset(media_offset),.fdc_media_wdata(media_wdata),.fdc_media_mark_deleted(media_mark_deleted),
  .fdc_media_rsp_valid(media_rsp_valid),.fdc_media_rsp_ready(media_rsp_ready),.fdc_media_rdata(media_rdata),
  .fdc_media_error(media_error),.fdc_media_deleted(media_deleted),
  .keyboard_attached(1'b1),.keyboard_event_valid(keyboard_event_valid),.keyboard_event_ready(keyboard_event_ready),
  .keyboard_event_code(keyboard_event_code),.keyboard_event_pressed(keyboard_event_pressed),
  .keyboard_joystick(keyboard_joystick),.keyboard_mouse_buttons(keyboard_mouse_buttons),
  .keyboard_external_clock(1'b1),.keyboard_external_data(1'b1),
  .mouse_x_step(mouse_x_step),.mouse_x_positive(mouse_x_positive),.mouse_y_step(mouse_y_step),.mouse_y_positive(mouse_y_positive),
  .pic_irq_external(8'b0),.parallel_busy(1'b0),.parallel_ack_n(1'b1),.parallel_paper_out(1'b0),
  .parallel_selected(1'b1),.parallel_error_n(1'b1),.parallel_control_asserted(4'b0),.parallel_link_value(board_links),
  .uart_sin(uart_sin),.uart_cts_n(1'b1),.uart_dsr_n(1'b1),.uart_ri_n(1'b1),.uart_dcd_n(1'b1),.uart_sout(uart_sout),
  .rtc_seed_valid(rtc_seed_valid),.rtc_seed_ready(rtc_seed_ready),.rtc_seed_address(rtc_seed_address),.rtc_seed_data(rtc_seed_data),
  .load_valid(load_valid),.load_write(load_write),.load_ready(load_ready),.load_address(load_address),
  .load_wdata(load_wdata),.load_be(load_be),.load_rsp_valid(load_rsp_valid),.load_rsp_ready(load_rsp_ready),.load_rdata(load_rdata),
  .x_valid(x_valid),.x_ready(x_ready),.x_rsp_valid(x_reply),.x_rsp_ready(x_rsp_ready),.x_rdata(8'hff),.x_error(1'b0),
  .cpu_reset(cpu_reset),.fault(fault),.halted(halted),.speaker(speaker),
  .video_ce(raw_ce),.hsync_n(raw_hs),.vsync_n(raw_vs),.csync_n(raw_cs),.tv_blank(raw_blank),
  .video_window(video_window),.video_irgb200(video_irgb200),.video_mono(video_mono),.video_width(video_width),.video_height(video_height),
  .cap_valid(cap_valid),.cap_urgent(cap_urgent),.cap_ready(cap_ready),.cap_address(cap_address),.cap_words(cap_words),.cap_data(cap_data),.cap_mask(cap_mask),.cap_take(cap_take),.cap_done(cap_done),
  .out_valid(out_valid),.out_ready(out_ready),.out_address(out_address),.out_words(out_words),.out_data_valid(out_data_valid),.out_done(out_done),.out_data(out_data),
  .red(raw_r),.green(raw_g),.blue(raw_b),.hpos(hpos),.vpos(vpos),.pixel_active(pixel_active),
  .underflow(underflow),.deadline_missed(deadline_missed),.word_miss(word_miss),
  .initialized(initialized),.sd_address(sd_address),.sd_bank(sd_bank),.sd_cs_n(sd_cs_n),
  .sd_ras_n(sd_ras_n),.sd_cas_n(sd_cas_n),.sd_we_n(sd_we_n),.sd_cke(sd_cke),.sd_dqm(sd_dqm),
  .dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
 assign video_error=underflow || deadline_missed || word_miss;
 // The IGA beam position and RGB are aligned. RGB and its qualifiers are
 // delayed one service clock so the OSD's synchronous bitmap read matches.
 generate if(OUTPUT_CONVERTER)begin:with_output
 assign video_ce=1'b1;assign tv_blank=1'b0;assign hsync_n=separate_hsync;
 pc1640_output output_stage(.clk(clk),.cold_reset(cold_reset),.source_reset(cpu_reset),.pixel_ce(raw_ce),.window(video_window),
  .native_irgb200(video_irgb200),.native_mono(video_mono),.native_x(hpos),.native_y(vpos),.native_width(video_width),.native_height(video_height),.native_red(raw_r),.native_green(raw_g),.native_blue(raw_b),
  .video_clk(video_clk),.video_reset(video_reset),.vga(vga),.tv_pal(!menu_status[17]),.tv_safe(!menu_status[18]),
  .osd_write(osd_write),.osd_enabled(osd_enabled),.osd_address(osd_address),.osd_data(osd_data),
  .cap_valid(cap_valid),.cap_urgent(cap_urgent),.cap_ready(cap_ready),.cap_address(cap_address),.cap_words(cap_words),.cap_data(cap_data),.cap_mask(cap_mask),.cap_take(cap_take),.cap_done(cap_done),
  .out_valid(out_valid),.out_ready(out_ready),.out_address(out_address),.out_words(out_words),.out_data_valid(out_data_valid),.out_done(out_done),.out_data(out_data),
  .red(red),.green(green),.blue(blue),.hs(separate_hsync),.vs(vsync_n),.cs(csync_n),
  .presentation_ce(),.presentation_de(),.presentation_hsync(),.presentation_field(),.published_frames(),.dropped_frames(),.missed_lines());
 end else begin:without_output
 assign separate_hsync=hsync_n;assign cap_valid=0;assign cap_urgent=0;assign cap_address=0;assign cap_words=0;assign cap_data=0;assign cap_mask=0;assign out_valid=0;assign out_address=0;assign out_words=0;
 reg osd_ce,osd_hs,osd_vs,osd_cs,osd_blank;
 reg [5:0] osd_r,osd_g,osd_b;
 always @(posedge clk)begin
  osd_ce<=raw_ce;osd_hs<=raw_hs;osd_vs<=raw_vs;osd_cs<=raw_cs;osd_blank<=raw_blank;
  osd_r<=raw_r;osd_g<=raw_g;osd_b<=raw_b;
 end
 pc1640_mist_osd osd(.clk(clk),.reset(cold_reset),.enabled(osd_enabled),.write(osd_write),.address(osd_address),.data(osd_data),
  .hpos(hpos),.vpos(vpos),.active(pixel_active),.ce_in(osd_ce),.hs_in(osd_hs),.vs_in(osd_vs),.cs_in(osd_cs),.blank_in(osd_blank),
  .r_in(osd_r),.g_in(osd_g),.b_in(osd_b),.ce(video_ce),.hs(hsync_n),.vs(vsync_n),.cs(csync_n),.blank(tv_blank),.red(red),.green(green),.blue(blue));
 end endgenerate
endmodule
