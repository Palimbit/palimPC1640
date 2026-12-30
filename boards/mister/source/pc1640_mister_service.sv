// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// MiSTer board service: ROM and DSP image loaders, disk images, inputs,
// menu options, the PC1640 main board with its SDRAM controller, and the
// sound cards of the expansion slots.
// Two video outputs: the native raster in the service clock, and the raster
// of the frame converter in video_clk: TV, one pixel every four clocks, or
// VGA 800x600, one pixel per clock. The VGA raster never stops, so the
// startup and status picture goes through the converter too.
// The expansion slots hold the sound cards (pc1640_mister_sound); the
// Sound Blaster DSP image arrives through its own loader.
module pc1640_mister_service #(parameter bit MEMORY96=1,parameter bit BOARD_TIME=1)(
 input wire [64:0] host_time, // RTC of hps_io
 input wire clk,memory_clk,cold_reset,warm_reset,focus,
 input wire video_clk,video_reset,
 // Converter raster: 0 TV, 1 VGA 800x600. It changes with video_reset high.
 input wire converter_vga,
 input wire status_show,status_ce,status_window,input wire [9:0] status_x,input wire [8:0] status_y,
 input wire [5:0] status_red,status_green,status_blue,
 input wire ioctl_download,ioctl_wr,input wire [15:0] ioctl_index,ioctl_dout,
 input wire [26:0] ioctl_addr,output wire ioctl_wait,
 input wire [3:0] img_mounted,input wire img_readonly,allow_a_writes,allow_b_writes,allow_hd_writes,input wire [63:0] img_size,
 output wire [3:0] sd_rd,sd_wr,output wire [31:0] sd_lba,input wire [3:0] sd_ack,
 input wire [12:0] sd_buff_addr,input wire [15:0] sd_buff_dout,input wire sd_buff_wr,
 output wire [15:0] sd_buff_din,
 input wire [10:0] ps2_key,input wire [24:0] ps2_mouse,input wire [31:0] joystick_0,joystick_1,
 input wire uart_sin,uart_cts_n,uart_dsr_n,output wire uart_sout,uart_rts_n,uart_dtr_n,
 input wire hd_enabled,speaker_enabled,drive_sounds_enabled,ems_enabled,video_fast,disk_fast,tv_output,tv_pal,tv_safe,input wire [7:0] menu_options,
 // 8087 in the main board socket, status bit 29.
 input wire ndp_selected,
 // Drive B, status bits 28:27: 0 720K, 1 360K, 2 or 3 no drive B.
 input wire [1:0] drive_b,
 input wire [1:0] floppy_volume,hd_volume,
 // Sound cards: sound_mode 0 none, 1 AdLib, 2 Sound Blaster.
 input wire [1:0] sound_mode,sb_irq_select,input wire sb_base_240,dsp_image_201,mpu_enabled,
 output wire midi_tx,midi_active,input wire midi_rx,
 output wire [15:0] status_menumask,
 output wire signed [15:0] audio_pcm,output wire speaker,video_ce,hsync_n,vsync_n,csync_n,tv_blank,
 output wire [5:0] red,green,blue,output wire [9:0] hpos,output wire [8:0] vpos,
 output reg tv_selected,output wire tv_ce,tv_de,tv_hsync,tv_vsync,tv_field,output wire [5:0] tv_red,tv_green,tv_blue,
 output wire rom_ready,loader_error,disk_error,input_error,fdc_media_present,cpu_reset,fault,halted,unsupported,video_error,initialized,
 output wire [15:0] rom_bytes,output wire [31:0] rom_crc,
 output wire [223:0] architectural_state,output wire retired,
 output wire [31:0] fdc_media_operations,fdc_dma_bytes,keyboard_received,
 output wire [12:0] sd_address,output wire [1:0] sd_bank,
 output wire sd_cs_n,sd_ras_n,sd_cas_n,sd_we_n,sd_cke,output wire [1:0] sd_dqm,
 output wire [15:0] dq_o,output wire dq_oe,input wire [15:0] dq_i
);
 wire run_enable,write_protected;
 wire board_hd,board_ems,board_video_fast,floppy_b_disabled,floppy_b_40;wire [2:0] board_links;wire [9:0] board_switches;
 pc1640_menu_board board_options(.clk(clk),.reset(cold_reset),.cpu_reset(cpu_reset),
  .requested({ems_enabled,1'b0,menu_options,hd_enabled,2'b0,video_fast,2'b0}),.drive_b(drive_b),.hd_enabled(board_hd),
  .ems_enabled(board_ems),.video_fast(board_video_fast),.floppy_b_disabled(floppy_b_disabled),.floppy_b_40(floppy_b_40),.links(board_links),.switches_on(board_switches),.applied());
 // Changing the 8087 option restarts the PC; the socket takes the new
 // setting during that reset.
 wire ndp_fitted,ndp_restart;
 pc1640_ndp_option ndp_option(.clk(clk),.cold_reset(cold_reset),.cpu_reset(cpu_reset),.selected(ndp_selected),
  .fitted(ndp_fitted),.restart(ndp_restart));
 // Show the HD image selector while activation is pending so mounting can reset the PC.
 // H0 hides Floppy B 720K, H2 Floppy B 360K (the same image slot S1).
 assign status_menumask={13'b0,floppy_b_disabled || !floppy_b_40,!(hd_enabled || board_hd),floppy_b_disabled || floppy_b_40};
 wire load_valid,load_write,load_ready,load_rsp_valid,load_rsp_ready;
 wire [17:0] load_address;wire [31:0] load_wdata,load_rdata;wire [3:0] load_be;
 wire rtc_seed_valid,rtc_seed_ready;wire [5:0] rtc_seed_address;wire [7:0] rtc_seed_data;
 wire media_valid,media_ready,media_write,media_rsp_valid,media_rsp_ready,media_deleted,media_mark_deleted;
 /* verilator lint_off UNUSEDSIGNAL */ wire [31:0] media_lba;wire [1:0] media_unit;wire [3:0] mounted_units,unit_write_protected; /* verilator lint_on UNUSEDSIGNAL */ // unit 0 reaches the floppy controller through fdc_media_present and write_protected
 wire a_8spt,a_10spt,a_single_sided,b_image_40,hd_rom_ready;wire [31:0] hd_sectors;wire [1:0] hd_type;wire [8:0] media_offset;wire [7:0] media_wdata,media_rdata;wire [2:0] media_error;
 wire keyboard_event_valid,keyboard_event_ready,keyboard_event_pressed;
 wire [6:0] keyboard_event_code;wire [5:0] keyboard_joystick;wire [1:0] keyboard_mouse_buttons;
 wire mouse_x_step,mouse_x_positive,mouse_y_step,mouse_y_positive;
 // A download goes to the DSP image loader or to the ROM loader, chosen by
 // its index when it starts. Only a ROM download holds and resets the PC.
 wire dsp_index,dsp_ioctl_wait,rom_ioctl_wait;reg previous_download,dsp_transaction;
 wire route_dsp=previous_download ? dsp_transaction:dsp_index;
 wire rom_download=ioctl_download && !route_dsp;
 assign ioctl_wait=rom_ioctl_wait || dsp_ioctl_wait;
 always @(posedge clk)begin
  if(cold_reset)begin previous_download<=0;dsp_transaction<=0;end
  else begin previous_download<=ioctl_download;if(ioctl_download && !previous_download)dsp_transaction<=dsp_index;end
 end
 wire dsp_load_hold,dsp_load_start,dsp_load_write,dsp_load_finish;wire [12:0] dsp_load_addr;wire [7:0] dsp_load_data;
 pc1640_mister_dsp_loader dsp_loader(.clk(clk),.reset(cold_reset),.ioctl_download(ioctl_download && route_dsp),
  .ioctl_wr(ioctl_wr && route_dsp),.ioctl_index(ioctl_index),.ioctl_addr(ioctl_addr),.ioctl_dout(ioctl_dout),
  .selected(dsp_index),.ioctl_wait(dsp_ioctl_wait),.hold(dsp_load_hold),.load_start(dsp_load_start),
  .load_write(dsp_load_write),.load_finish(dsp_load_finish),.load_addr(dsp_load_addr),.load_data(dsp_load_data));
 pc1640_mister_loader loader(.clk(clk),.reset(cold_reset),.initialized(initialized),
  .ioctl_download(rom_download),.ioctl_wr(ioctl_wr && !route_dsp),.ioctl_index(ioctl_index),.ioctl_dout(ioctl_dout),.ioctl_addr(ioctl_addr),.ioctl_wait(rom_ioctl_wait),
  .rom_ready(rom_ready),.hd_rom_ready(hd_rom_ready),.error(loader_error),.bytes_received(rom_bytes),.rom_crc(rom_crc),
  .load_valid(load_valid),.load_write(load_write),.load_ready(load_ready),.load_address(load_address),.load_wdata(load_wdata),.load_be(load_be),
  .load_rsp_valid(load_rsp_valid),.load_rsp_ready(load_rsp_ready),.load_rdata(load_rdata),
  .rtc_seed_valid(rtc_seed_valid),.rtc_seed_ready(rtc_seed_ready),.rtc_seed_address(rtc_seed_address),.rtc_seed_data(rtc_seed_data));
 assign run_enable=rom_ready && !rom_download && !rom_ioctl_wait && !rtc_seed_valid;
 reg old_warm,old_download,old_hd_mount;
 wire hd_mount_reset=rom_ready && (hd_enabled || board_hd) && img_mounted[2] && !old_hd_mount;
 // The core reads a settings file during the reset that its mount causes.
 wire settings_load;
 wire time_valid,time_ready,time_done;wire [2:0] time_index;wire [7:0] time_data;
 palim_time_packet time_packet(.clk(clk),.rtc(host_time),.done(time_done),.ready(time_ready),.valid(time_valid),.index(time_index),.data(time_data));
 wire guest_reset=warm_reset || hd_mount_reset || ndp_restart || settings_load;
 always @(posedge clk)begin
  if(cold_reset)begin old_warm<=0;old_download<=0;old_hd_mount<=0;end
  else begin old_warm<=guest_reset;old_download<=rom_download;old_hd_mount<=img_mounted[2];end
 end
 pc1640_mister_disk disk(.machine_reset(cpu_reset),.clk(clk),.reset(cold_reset),.flush((guest_reset && !old_warm) || (rom_download && !old_download)),
  .allow_a_writes(allow_a_writes),.allow_b_writes(allow_b_writes),.allow_hd_writes(allow_hd_writes),.img_mounted(img_mounted),.img_readonly(img_readonly),.img_size(img_size),
  .media_present(fdc_media_present),.write_protected(write_protected),.error(disk_error),
  .mounted_units(mounted_units),.unit_write_protected(unit_write_protected),.floppy_a_8spt(a_8spt),.floppy_a_10spt(a_10spt),.floppy_a_single_sided(a_single_sided),.floppy_b_image_40(b_image_40),.hd_media_sectors(hd_sectors),.hd_drive_type(hd_type),.settings_load(settings_load),
  .sd_rd(sd_rd),.sd_wr(sd_wr),.sd_lba(sd_lba),.sd_ack(sd_ack),.sd_buff_addr(sd_buff_addr),.sd_buff_dout(sd_buff_dout),.sd_buff_wr(sd_buff_wr),.sd_buff_din(sd_buff_din),
  .media_valid(media_valid),.media_ready(media_ready),.media_write(media_write),.media_unit(media_unit),.media_lba(media_lba),.media_offset(media_offset),.media_wdata(media_wdata),.media_mark_deleted(media_mark_deleted),
  .media_rsp_valid(media_rsp_valid),.media_rsp_ready(media_rsp_ready),.media_rdata(media_rdata),.media_error(media_error),.media_deleted(media_deleted));
 pc1640_mister_inputs inputs(.clk(clk),.reset(cold_reset),.focus(focus),.ps2_key(ps2_key),.ps2_mouse(ps2_mouse),.joystick_0(joystick_0),.joystick_1(joystick_1),
  .event_valid(keyboard_event_valid),.event_ready(keyboard_event_ready),.event_code(keyboard_event_code),.event_pressed(keyboard_event_pressed),
  .joystick(keyboard_joystick),.mouse_buttons(keyboard_mouse_buttons),.x_step(mouse_x_step),.x_positive(mouse_x_positive),.y_step(mouse_y_step),.y_positive(mouse_y_positive),.error(input_error));
 // Expansion slots: I/O cycles, DMA, interrupt and DMA requests, sound.
 wire x_valid,x_ready,x_write,x_rsp_valid,x_rsp_ready;wire [15:0] x_address;wire [7:0] x_wdata,x_rdata;
 wire dma_dev_valid,dma_dev_ready,dma_dev_write,dma_dev_rsp_valid,dma_dev_rsp_ready,dma_dev_error;
 wire [1:0] dma_dev_channel;wire [7:0] dma_dev_wdata,dma_dev_rdata;
 wire [3:0] slot_drq;wire [7:0] slot_irq;wire signed [15:0] board_pcm;
 /* verilator lint_off UNUSEDSIGNAL */ wire dsp_image_valid,dsp_load_error; /* verilator lint_on UNUSEDSIGNAL */
 pc1640_mister_sound #(.CLOCK_HZ(48000000)) slots(.clk(clk),.power_reset(cold_reset),.system_reset(cpu_reset),
  .sound_mode(sound_mode),.sb_irq_select(sb_irq_select),.sb_base_240(sb_base_240),.dsp_image_201(dsp_image_201),.mpu_enabled(mpu_enabled),
  .dsp_load_hold(dsp_load_hold),.dsp_load_start(dsp_load_start),.dsp_load_write(dsp_load_write),.dsp_load_finish(dsp_load_finish),
  .dsp_load_addr(dsp_load_addr),.dsp_load_data(dsp_load_data),.dsp_image_valid(dsp_image_valid),.dsp_load_error(dsp_load_error),
  .io_valid(x_valid),.io_ready(x_ready),.io_write(x_write),.io_address(x_address),.io_wdata(x_wdata),
  .io_rsp_valid(x_rsp_valid),.io_rsp_ready(x_rsp_ready),.io_rdata(x_rdata),
  .dma_valid(dma_dev_valid),.dma_ready(dma_dev_ready),.dma_write(dma_dev_write),.dma_channel(dma_dev_channel),.dma_wdata(dma_dev_wdata),
  .dma_rsp_valid(dma_dev_rsp_valid),.dma_rsp_ready(dma_dev_rsp_ready),.dma_rdata(dma_dev_rdata),.dma_error(dma_dev_error),
  .drq(slot_drq),.irq(slot_irq),.midi_tx(midi_tx),.midi_active(midi_active),.midi_rx(midi_rx),
  .board_sample(board_pcm),.audio_pcm(audio_pcm));
 wire underflow,deadline_missed,word_miss;
 wire video_window,video_irgb200,video_mono;
 wire [11:0] video_width,video_height;
 wire [5:0] raw_r,raw_g,raw_b;
 wire cap_valid,cap_urgent,cap_ready,cap_take,cap_done;
 wire out_valid,out_ready,out_data_valid,out_done;
 wire [22:0] cap_address,out_address;
 wire [3:0] cap_words,cap_mask,out_words;
 wire [31:0] cap_data,out_data;
 // The disk controllers report an error when a sector takes more than 2 s; the
 // disk module keeps waiting for it. A host transport bound, not 765 timing.
 pc1640_sdram_core #(.MEDIA_TIMEOUT_CLOCKS(96000000),.FONT_CACHE(1),.EXPANSIONS(1),.OUTPUT_CONVERTER(1),.MEMORY96(MEMORY96),.SCAN_GUARD(1),.NDP_SOCKET(1'b1),.BOARD_TIME(BOARD_TIME)) machine(.ndp_fitted(ndp_fitted),
  .clk(clk),.memory_clk(memory_clk),.cold_reset(cold_reset),.warm_reset(guest_reset || rom_download),.run_enable(run_enable && initialized),
  .intr_pin(1'b0),.nmi_pin(1'b0),.test_pin(1'b0),.switches_on(board_switches),
  .lightpen(1'b0),.lightpen_button_n(1'b1),.expansion_io_check(1'b0),
  .dma_dreq(slot_drq),.dma_eop_n(1'b1),.dma_dev_valid(dma_dev_valid),.dma_dev_ready(dma_dev_ready),
  .dma_dev_write(dma_dev_write),.dma_dev_channel(dma_dev_channel),.dma_dev_wdata(dma_dev_wdata),
  .dma_dev_rsp_valid(dma_dev_rsp_valid),.dma_dev_rsp_ready(dma_dev_rsp_ready),.dma_dev_rdata(dma_dev_rdata),.dma_dev_error(dma_dev_error),
  .fdc_media_present(fdc_media_present),.fdc_write_protected(write_protected),
  // Drive B's medium is present only when a drive is fitted and the image
  // is of the drive's own type.
  .fdc_b_disabled(floppy_b_disabled),.fdc_b_40_cylinders(floppy_b_40),.fdc_b_media_present(mounted_units[1] && !floppy_b_disabled && b_image_40==floppy_b_40),.fdc_b_write_protected(unit_write_protected[1]),.fdc_a_8spt(a_8spt),.fdc_a_10spt(a_10spt),.fdc_a_single_sided(a_single_sided),
  .ems_enabled(board_ems),.hd_enabled(board_hd),.hd_rom_ready(hd_rom_ready),.adlib_enabled(1'b0),.speaker_enabled(speaker_enabled),.drive_sounds_enabled(drive_sounds_enabled),
  .video_fast(board_video_fast),.disk_fast(disk_fast),.floppy_volume(floppy_volume),.hd_volume(hd_volume),
  .hd_media_present(mounted_units[2]),.hd_write_protected(unit_write_protected[2]),.hd_media_sectors(hd_sectors),.hd_drive_type(hd_type),
  .fdc_media_unit(media_unit),.audio_pcm(board_pcm),.audio_dac(),
  .settings_load(settings_load),.settings_present(mounted_units[3]),
  .time_valid(time_valid),.time_ready(time_ready),.time_index(time_index),.time_data(time_data),.time_done(time_done),
  .fdc_media_valid(media_valid),.fdc_media_ready(media_ready),.fdc_media_write(media_write),
  .fdc_media_lba(media_lba),.fdc_media_offset(media_offset),.fdc_media_wdata(media_wdata),.fdc_media_mark_deleted(media_mark_deleted),
  .fdc_media_rsp_valid(media_rsp_valid),.fdc_media_rsp_ready(media_rsp_ready),.fdc_media_rdata(media_rdata),
  .fdc_media_error(media_error),.fdc_media_deleted(media_deleted),
  .keyboard_attached(1'b1),.keyboard_event_valid(keyboard_event_valid),.keyboard_event_ready(keyboard_event_ready),
  .keyboard_event_code(keyboard_event_code),.keyboard_event_pressed(keyboard_event_pressed),
  .keyboard_joystick(keyboard_joystick),.keyboard_mouse_buttons(keyboard_mouse_buttons),
  .keyboard_external_clock(1'b1),.keyboard_external_data(1'b1),
  .mouse_x_step(mouse_x_step),.mouse_x_positive(mouse_x_positive),.mouse_y_step(mouse_y_step),.mouse_y_positive(mouse_y_positive),
  .pic_irq_external(slot_irq),.parallel_busy(1'b0),.parallel_ack_n(1'b1),.parallel_paper_out(1'b0),
  .parallel_selected(1'b1),.parallel_error_n(1'b1),.parallel_control_asserted(4'b0),.parallel_link_value(board_links),
  .uart_sin(uart_sin),.uart_cts_n(uart_cts_n),.uart_dsr_n(uart_dsr_n),.uart_ri_n(1'b1),.uart_dcd_n(1'b1),.uart_sout(uart_sout),.uart_rts_n(uart_rts_n),.uart_dtr_n(uart_dtr_n),
  .rtc_seed_valid(rtc_seed_valid),.rtc_seed_ready(rtc_seed_ready),.rtc_seed_address(rtc_seed_address),.rtc_seed_data(rtc_seed_data),
  .load_valid(load_valid),.load_write(load_write),.load_ready(load_ready),.load_address(load_address),
  .load_wdata(load_wdata),.load_be(load_be),.load_rsp_valid(load_rsp_valid),.load_rsp_ready(load_rsp_ready),.load_rdata(load_rdata),
  .x_valid(x_valid),.x_ready(x_ready),.x_write(x_write),.x_address(x_address),.x_wdata(x_wdata),
  .x_rsp_valid(x_rsp_valid),.x_rsp_ready(x_rsp_ready),.x_rdata(x_rdata),.x_error(1'b0),
  .architectural_state(architectural_state),.retired(retired),.unsupported(unsupported),.fdc_media_operations(fdc_media_operations),.fdc_dma_bytes(fdc_dma_bytes),.keyboard_received(keyboard_received),
  .cpu_reset(cpu_reset),.fault(fault),.halted(halted),.speaker(speaker),
  .video_ce(video_ce),.hsync_n(hsync_n),.vsync_n(vsync_n),.csync_n(csync_n),.tv_blank(tv_blank),
  .red(raw_r),.green(raw_g),.blue(raw_b),.hpos(hpos),.vpos(vpos),
  .video_window(video_window),.video_irgb200(video_irgb200),.video_mono(video_mono),.video_width(video_width),.video_height(video_height),
  .cap_valid(cap_valid),.cap_urgent(cap_urgent),.cap_ready(cap_ready),.cap_address(cap_address),.cap_words(cap_words),
  .cap_data(cap_data),.cap_mask(cap_mask),.cap_take(cap_take),.cap_done(cap_done),
  .out_valid(out_valid),.out_ready(out_ready),.out_address(out_address),.out_words(out_words),
  .out_data_valid(out_data_valid),.out_done(out_done),.out_data(out_data),
  .underflow(underflow),.deadline_missed(deadline_missed),.word_miss(word_miss),
  .initialized(initialized),.sd_address(sd_address),.sd_bank(sd_bank),.sd_cs_n(sd_cs_n),
  .sd_ras_n(sd_ras_n),.sd_cas_n(sd_cas_n),.sd_we_n(sd_we_n),.sd_cke(sd_cke),.sd_dqm(sd_dqm),
  .dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
 assign video_error=underflow || deadline_missed || word_miss;
 // The native raster goes to the MiSTer scaler; the TV raster of the frame
 // converter goes to the analog output. The selection changes at the start
 // of a native frame or while the guest is in reset.
 always @(posedge clk)begin
  if(cold_reset || cpu_reset)tv_selected<=tv_output;
  else if(video_ce && hpos==0 && vpos==0)tv_selected<=tv_output;
 end
 pc1640_monitor_colour colour(.irgb(video_irgb200),.mono(video_mono),.red_in(raw_r),.green_in(raw_g),.blue_in(raw_b),
  .red(red),.green(green),.blue(blue));
 wire status_picture=status_show && converter_vga;
 pc1640_output #(.TV_DIVIDE(4)) display(.clk(clk),.cold_reset(cold_reset),.source_reset((cpu_reset && !status_picture) || !tv_selected),
  .pixel_ce(status_picture ? status_ce:video_ce),.window(status_picture ? status_window:video_window),
  .native_x(status_picture ? status_x:hpos),.native_y(status_picture ? status_y:vpos),
  .native_width(status_picture ? 12'd640:video_width),.native_height(status_picture ? 12'd400:video_height),
  .native_red(status_picture ? status_red:raw_r),.native_green(status_picture ? status_green:raw_g),.native_blue(status_picture ? status_blue:raw_b),
  .native_irgb200(video_irgb200 && !status_picture),.native_mono(video_mono && !status_picture),
  .video_clk(video_clk),.video_reset(video_reset),.vga(converter_vga),.tv_pal(tv_pal),.tv_safe(tv_safe),
  .osd_write(1'b0),.osd_enabled(1'b0),.osd_address(11'b0),.osd_data(8'b0),
  .cap_valid(cap_valid),.cap_urgent(cap_urgent),.cap_ready(cap_ready),.cap_address(cap_address),.cap_words(cap_words),
  .cap_data(cap_data),.cap_mask(cap_mask),.cap_take(cap_take),.cap_done(cap_done),
  .out_valid(out_valid),.out_ready(out_ready),.out_address(out_address),.out_words(out_words),
  .out_data_valid(out_data_valid),.out_done(out_done),.out_data(out_data),
  .red(tv_red),.green(tv_green),.blue(tv_blue),.hs(),.vs(tv_vsync),.cs(),
  .presentation_ce(tv_ce),.presentation_de(tv_de),.presentation_hsync(tv_hsync),.presentation_field(tv_field),
  .published_frames(),.dropped_frames(),.missed_lines());
endmodule
