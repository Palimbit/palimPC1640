// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Top level (emu) of the PC1640 core for MiSTer, inside the MiSTer framework.
module emu(
 `include "sys/emu_ports.vh"
);
 assign ADC_BUS='z;assign USER_OUT='1;assign {SD_SCK,SD_MOSI,SD_CS}='z;
 assign {DDRAM_CLK,DDRAM_BURSTCNT,DDRAM_ADDR,DDRAM_DIN,DDRAM_BE,DDRAM_RD,DDRAM_WE}='0;
 assign {VGA_SL,VGA_DISABLE,HDMI_FREEZE,HDMI_BLACKOUT,HDMI_BOB_DEINT}='0;
 assign AUDIO_S=1;assign AUDIO_MIX=3;assign LED_POWER=0;assign BUTTONS=0;
 assign VIDEO_ARX=13'd4;assign VIDEO_ARY=13'd3;
 `include "pc1640_mister_conf.vh"
 wire clk,memory_clk,forwarded,capture_clk,locked;pll pll(.refclk(CLK_50M),.rst(1'b0),.outclk_0(clk),.outclk_1(forwarded),.outclk_2(capture_clk),.outclk_3(memory_clk),.locked(locked));
 reg [2:0] release_pipe=0;
 always @(posedge clk or negedge locked)if(!locked)release_pipe<=0;else release_pipe<={release_pipe[1:0],1'b1};
 wire cold_reset=!release_pipe[2];
 reg [1:0] reset_sync=3,focus_sync=0;
 always @(posedge clk)begin reset_sync<={reset_sync[0],RESET};focus_sync<={focus_sync[0],OSD_STATUS};end
 /* verilator lint_off UNUSEDSIGNAL */ wire [127:0] status;wire [1:0] buttons;wire [10:0] ps2_key;wire [24:0] ps2_mouse;wire [31:0] joystick_0,joystick_1; /* verilator lint_on UNUSEDSIGNAL */ // the framework gives 128 status bits and two buttons; the menu uses a few
 wire [15:0] status_menumask;wire forced_scandoubler;
 wire ioctl_download,ioctl_wr,ioctl_wait;wire [15:0] ioctl_index,ioctl_dout;wire [26:0] ioctl_addr;
 wire [35:0] ext_bus;assign ext_bus[32]=0;
 wire [3:0] img_mounted,sd_rd,sd_wr,sd_ack;wire img_readonly;wire [63:0] img_size;
 wire [31:0] sd_lba[4];wire [5:0] sd_blk_cnt[4];
 wire [31:0] common_lba;wire [15:0] common_din;
 assign sd_blk_cnt[0]=0;assign sd_lba[0]=common_lba;assign sd_buff_din[0]=common_din;
 assign sd_blk_cnt[1]=0;assign sd_lba[1]=common_lba;assign sd_buff_din[1]=common_din;
 assign sd_blk_cnt[2]=0;assign sd_lba[2]=common_lba;assign sd_buff_din[2]=common_din;
 assign sd_blk_cnt[3]=0;assign sd_lba[3]=common_lba;assign sd_buff_din[3]=common_din;
 wire signed [15:0] audio_pcm;
 // Sound card, status bits 33:32 in menu order AdLib, None, Sound Blaster
 // (3 is taken as Sound Blaster), so a cleared status selects the AdLib;
 // sound_mode is 0 none, 1 AdLib, 2 Sound Blaster. Bit 3, the SiDi's
 // AdLib, is not used here.
 wire [1:0] sound_mode=status[33:32]==0 ? 2'd1:status[33:32]==1 ? 2'd0:2'd2;
 // SB IRQ, status bits 36:35 in menu order 7, 5, 3 (3 is taken as 7).
 wire [1:0] sb_irq_select=status[36:35]==3 ? 2'd0:status[36:35];
 // The UART to the HPS serves the serial port, or MIDI (MidiLink) while the
 // MPU-401 is on.
 wire midi_tx,midi_active,com_tx;
 wire [12:0] sd_buff_addr;wire [15:0] sd_buff_dout,sd_buff_din[4];wire sd_buff_wr;
 wire [64:0] host_time;
 hps_io #(.CONF_STR(CONF_STR),.VDNUM(4),.WIDE(1)) hps_io(
  .clk_sys(clk),.HPS_BUS(HPS_BUS),.EXT_BUS(ext_bus),.status(status),.buttons(buttons),
  .ps2_key(ps2_key),.ps2_mouse(ps2_mouse),.joystick_0(joystick_0),.joystick_1(joystick_1),
  .ioctl_download(ioctl_download),.ioctl_wr(ioctl_wr),.ioctl_wait(ioctl_wait),.ioctl_index(ioctl_index),.ioctl_addr(ioctl_addr),.ioctl_dout(ioctl_dout),
  .img_mounted(img_mounted),.img_readonly(img_readonly),.img_size(img_size),
  .sd_rd(sd_rd),.sd_wr(sd_wr),.sd_ack(sd_ack),.sd_lba(sd_lba),.sd_blk_cnt(sd_blk_cnt),
  .sd_buff_addr(sd_buff_addr),.sd_buff_dout(sd_buff_dout),.sd_buff_wr(sd_buff_wr),.sd_buff_din(sd_buff_din),
  .status_in(128'b0),.status_set(1'b0),.status_menumask(status_menumask),.info_req(1'b0),.info(8'b0),
  .ioctl_upload_req(1'b0),.ioctl_upload_index(8'b0),.ioctl_din(16'b0),.new_vmode(1'b0),.video_rotated(1'b0),
  .RTC(host_time),.forced_scandoubler(forced_scandoubler));
 wire [12:0] native_address;wire [1:0] native_mask,pin_mask;wire [15:0] dq_o,dq_i;wire dq_oe;
 pc1640_mister_sdram_phy phy(.capture_clk(capture_clk),.forwarded(forwarded),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i),.SDRAM_DQ(SDRAM_DQ),.SDRAM_CLK(SDRAM_CLK));
 // The same sparse subset of chip 0 works with the 32, 64 and 128 MiB modules.
 mister_sdram_pins memory_pins(.address(native_address),.mask(native_mask),.ras_n(SDRAM_nRAS),.sdram_address(SDRAM_A),.sdram_mask(pin_mask));
 assign {SDRAM_DQMH,SDRAM_DQML}=pin_mask;
 wire ready,loader_error,disk_error,input_error,fault,unsupported;
 wire raw_ce,raw_hs,raw_vs,raw_blank;wire [5:0] raw_r,raw_g,raw_b;wire [15:0] rom_bytes;
 // Analog output, status bits 41:40: 0 VGA from the scaler, 1 TV 15 kHz,
 // 2 VGA 800x600 from the frame converter. HDMI always shows the scaler.
 // In 0 the scaler takes the native raster and the analog output shows the
 // scaler too. The framework has one video input for both outputs, so in 1
 // and 2 the scaler takes the converter's raster. The 800x600 raster has a
 // clock of its own and does not follow the modes of the IGA.
 // forced_scandoubler in MiSTer.ini turns TV into VGA from the scaler.
 wire tv_request=status[41:40]==2'd1 && !forced_scandoubler;
 wire vga_request=status[41:40]==2'd2;
 wire video_clk,video_locked,vga_raster;
 pc1640_mister_video_clock video_clock(.refclk(CLK_50M),.service_clk(clk),.cold_reset(cold_reset),.vga_request(vga_request),
  .video_clk(video_clk),.locked(video_locked),.vga(vga_raster));
 wire tv_selected,tv_ce,tv_de,tv_hs,tv_vs,tv_field;wire [5:0] tv_r,tv_g,tv_b;
 reg show_status;
 wire intro_ce,intro_hs,intro_vs,intro_de;wire [7:0] intro_r,intro_g,intro_b;wire [9:0] intro_x;wire [8:0] intro_y;
 (* altera_attribute="-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg tv_meta,status_meta,vga_meta;
 reg tv_video,status_video,vga_video;
 always @(posedge video_clk or negedge video_locked)begin
  if(!video_locked)begin tv_meta<=0;tv_video<=0;status_meta<=1;status_video<=1;vga_meta<=0;vga_video<=0;end
  else begin tv_meta<=tv_selected;tv_video<=tv_meta;status_meta<=show_status;status_video<=status_meta;vga_meta<=vga_raster;vga_video<=vga_meta;end
 end
 pc1640_mister_service #(.MEMORY96(1'b0)) service(.host_time(host_time),.clk(clk),.memory_clk(memory_clk),.cold_reset(cold_reset),.warm_reset(reset_sync[1] || status[0] || buttons[1]),.focus(focus_sync[1]),
  .video_clk(video_clk),.video_reset(!tv_video),.converter_vga(vga_raster),
  .status_show(show_status),.status_ce(intro_ce),.status_window(intro_de),.status_x(intro_x),.status_y(intro_y),
  .status_red(intro_r[7:2]),.status_green(intro_g[7:2]),.status_blue(intro_b[7:2]),
  .ioctl_download(ioctl_download),.ioctl_wr(ioctl_wr),.ioctl_wait(ioctl_wait),.ioctl_index(ioctl_index),.ioctl_addr(ioctl_addr),.ioctl_dout(ioctl_dout),
  .img_mounted(img_mounted),.img_readonly(img_readonly),.img_size(img_size),.allow_a_writes(status[1]),.allow_b_writes(status[16]),.allow_hd_writes(status[14]),.menu_options(status[13:6]),.drive_b(status[28:27]),.hd_enabled(status[5]),
  .speaker_enabled(!status[19]),.drive_sounds_enabled(status[4]),.ems_enabled(status[15]),.ndp_selected(status[29]),.video_fast(status[2]),.disk_fast(status[26]),
  .floppy_volume({status[22],status[23]}),.hd_volume({status[24],status[25]}),
  .sound_mode(sound_mode),.sb_irq_select(sb_irq_select),.sb_base_240(status[34]),.dsp_image_201(status[39]),.mpu_enabled(status[38]),
  .midi_tx(midi_tx),.midi_active(midi_active),.midi_rx(!midi_active || UART_RXD),.tv_output(tv_request || vga_request),.tv_pal(!status[17]),.tv_safe(!status[18]),.audio_pcm(audio_pcm),
  .sd_rd(sd_rd),.sd_wr(sd_wr),.sd_ack(sd_ack),.sd_lba(common_lba),.sd_buff_addr(sd_buff_addr),.sd_buff_dout(sd_buff_dout),.sd_buff_wr(sd_buff_wr),.sd_buff_din(common_din),
  .status_menumask(status_menumask),
  .ps2_key(ps2_key),.ps2_mouse(ps2_mouse),.joystick_0(joystick_0),.joystick_1(joystick_1),
  .uart_sin(midi_active || UART_RXD),.uart_cts_n(UART_CTS),.uart_dsr_n(UART_DSR),.uart_sout(com_tx),.uart_rts_n(UART_RTS),.uart_dtr_n(UART_DTR),
  .speaker(),.rom_ready(ready),.loader_error(loader_error),.disk_error(disk_error),.input_error(input_error),.fault(fault),.unsupported(unsupported),.initialized(),.rom_bytes(rom_bytes),
  .video_ce(raw_ce),.hsync_n(raw_hs),.vsync_n(raw_vs),.csync_n(),.tv_blank(raw_blank),.red(raw_r),.green(raw_g),.blue(raw_b),
  .tv_selected(tv_selected),.tv_ce(tv_ce),.tv_de(tv_de),.tv_hsync(tv_hs),.tv_vsync(tv_vs),.tv_field(tv_field),.tv_red(tv_r),.tv_green(tv_g),.tv_blue(tv_b),
  .sd_address(native_address),.sd_bank(SDRAM_BA),.sd_cs_n(SDRAM_nCS),.sd_ras_n(SDRAM_nRAS),.sd_cas_n(SDRAM_nCAS),.sd_we_n(SDRAM_nWE),.sd_cke(SDRAM_CKE),.sd_dqm(native_mask),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
 assign UART_TXD=midi_active ? midi_tx:com_tx;
 // The 8 MHz CPU clock is related to the service clock. Register its status before
 // exporting controls to the framework, whose asynchronous groups use CLK_SYS.
 reg unsupported_service;
 always @(posedge clk)if(cold_reset)unsupported_service<=0;else unsupported_service<=unsupported;
 wire [4:0] errors={unsupported_service,fault,input_error,disk_error,loader_error};
 pc1640_mister_startup startup(.clk(clk),.reset(cold_reset),.ready(ready),.errors(errors),.progress(rom_bytes),
  .ce(intro_ce),.hs(intro_hs),.vs(intro_vs),.de(intro_de),.red(intro_r),.green(intro_g),.blue(intro_b),.pixel_x(intro_x),.pixel_y(intro_y));
 // The startup picture replaces the native raster until the BIOS is loaded.
 // It is shown through the scaler, as the native raster; the 800x600 output
 // has it from the frame converter. A fault while the machine works never
 // hides its picture: the user LED blinks.
 always @(posedge clk)show_status<=!ready;
 reg scaled_ce,scaled_hs,scaled_vs,scaled_de;reg [7:0] scaled_r,scaled_g,scaled_b;
 always @(posedge clk)begin
  scaled_ce<=show_status ? intro_ce:raw_ce;
  scaled_hs<=show_status ? intro_hs:!raw_hs;scaled_vs<=show_status ? intro_vs:!raw_vs;scaled_de<=show_status ? intro_de:!raw_blank;
  scaled_r<=show_status ? intro_r:{raw_r,raw_r[5:4]};scaled_g<=show_status ? intro_g:{raw_g,raw_g[5:4]};scaled_b<=show_status ? intro_b:{raw_b,raw_b[5:4]};
 end
 wire cross_ce,cross_hs,cross_vs,cross_de;wire [7:0] cross_r,cross_g,cross_b;
 pc1640_mister_video_cross native_cross(.write_clk(clk),.write_reset(cold_reset),
  .ce_in(scaled_ce),.hs_in(scaled_hs),.vs_in(scaled_vs),.de_in(scaled_de),.r_in(scaled_r),.g_in(scaled_g),.b_in(scaled_b),
  .read_clk(video_clk),.read_reset(!video_locked),
  .ce(cross_ce),.hs(cross_hs),.vs(cross_vs),.de(cross_de),.red(cross_r),.green(cross_g),.blue(cross_b));
 // TV and VGA 800x600: the converter's raster straight to the analog output,
 // one pixel every four 54 MHz clocks or one per 40 MHz clock. Its sync is
 // negative in TV and positive in 800x600. Otherwise the scaler takes the native raster.
 reg analog_tv;
 always @(posedge video_clk)analog_tv<=tv_video && (!status_video || vga_video);
 assign CLK_VIDEO=video_clk;assign VGA_SCALER=!analog_tv;
 assign CE_PIXEL=analog_tv ? tv_ce:cross_ce;
 assign VGA_HS=analog_tv ? tv_hs^!vga_video:cross_hs;assign VGA_VS=analog_tv ? tv_vs^!vga_video:cross_vs;
 assign VGA_DE=analog_tv ? tv_de:cross_de;
 assign VGA_F1=analog_tv && tv_field;
 assign VGA_R=analog_tv ? {tv_r,tv_r[5:4]}:cross_r;assign VGA_G=analog_tv ? {tv_g,tv_g[5:4]}:cross_g;assign VGA_B=analog_tv ? {tv_b,tv_b[5:4]}:cross_b;
 assign AUDIO_L=audio_pcm;assign AUDIO_R=AUDIO_L;
 reg [23:0] heartbeat;always @(posedge clk)if(cold_reset)heartbeat<=0;else heartbeat<=heartbeat+1'b1;
 reg user_led;
 always @(posedge clk)if(cold_reset)user_led<=1;else user_led<=|errors ? heartbeat[22]:!ready;
 assign LED_USER=user_led;assign LED_DISK={1'b0,(|sd_rd) || (|sd_wr) || (|sd_ack)};
endmodule
