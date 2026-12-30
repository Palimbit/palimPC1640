// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// SiDi host interface: the MiST SPI protocol of the board's ARM controller.
// Loads the ROM file (16 KiB ROS followed by 32 KiB IGA ROM) and the optional
// hard disk ROM, reads the menu status, keyboard, mouse and joysticks, writes
// the OSD, seeds the CMOS and serves the sectors of A:, B:, C: and the settings
// file (image slot 3, 512 bytes) through a one-sector cache. No firmware or disk data is embedded in this module.
module pc1640_sidi_manager #(parameter integer EMPTY_CLOCKS=192000000)(
 // EMPTY_CLOCKS: how long a drive is empty while its disk is changed (4 s).
 // machine_reset: the PC restarts.
 input wire machine_reset,
 input wire clk,reset,sck,mosi,ss_data_n,ss_osd_n,ss_user_n,output wire miso,
 output reg run_enable,output reg warm_reset,output reg bios_ready,output wire physical_tv,
 output wire media_present,output wire write_protected,output reg management_error,
 output reg [3:0] mounted_units,output wire [3:0] unit_write_protected,output wire floppy_a_8spt,floppy_a_10spt,floppy_a_single_sided,floppy_b_image_40,
 output reg settings_load, // a valid settings file was mounted; the PC restarts
 output reg [31:0] menu_status,
 output reg hd_rom_ready,output reg hd_enabled,adlib_enabled,speaker_enabled,
 output wire [31:0] hd_media_sectors,output wire [1:0] hd_drive_type,
 output wire load_valid,load_write,input wire load_ready,output wire [17:0] load_address,
 output wire [31:0] load_wdata,output wire [3:0] load_be,
 input wire load_rsp_valid,output wire load_rsp_ready,input wire [31:0] load_rdata,
 output wire rtc_seed_valid,input wire rtc_seed_ready,output wire [5:0] rtc_seed_address,output wire [7:0] rtc_seed_data,
 input wire media_valid,output wire media_ready,input wire media_write,input wire [1:0] media_unit,input wire [31:0] media_lba,
 input wire [8:0] media_offset,input wire [7:0] media_wdata,input wire media_mark_deleted,
 output reg media_rsp_valid,input wire media_rsp_ready,output reg [7:0] media_rdata,output reg [2:0] media_error,
 output wire media_deleted,
 // Time of the board: the firmware sends it every second if a USB clock is
 // connected (command 22h, eight bytes).
 output wire time_valid,input wire time_ready,output wire [2:0] time_index,output wire [7:0] time_data,
 output reg osd_enabled,output wire osd_write,output wire [10:0] osd_address,output wire [7:0] osd_data,
 output wire [31:0] bios_crc,output wire [15:0] bios_bytes,
 output wire arm_read,arm_write,output wire [1:0] arm_unit,output wire [31:0] arm_lba,
 output wire keyboard_event_valid,input wire keyboard_event_ready,output wire [6:0] keyboard_event_code,output wire keyboard_event_pressed,
 output wire [5:0] keyboard_joystick,output wire [1:0] keyboard_mouse_buttons,
 output wire mouse_x_step,mouse_x_positive,mouse_y_step,mouse_y_positive
);
 wire rx_valid,rx_ready,rx_sof,frame_end,overflow;wire [7:0] rx_data;wire [1:0] rx_channel;
 wire [8:0] sector_address;wire sector_clock_enable;reg [7:0] sector_q;
 pc1640_mist_spi spi(.clk(clk),.reset(reset),.sck(sck),.mosi(mosi),.ss_data_n(ss_data_n),.ss_osd_n(ss_osd_n),.ss_user_n(ss_user_n),.miso(miso),
  .rx_valid(rx_valid),.rx_ready(rx_ready),.rx_data(rx_data),.rx_channel(rx_channel),.rx_sof(rx_sof),.frame_end(frame_end),.overflow(overflow),
  .sector_read(arm_read),.sector_write(arm_write),.sector_unit(arm_unit),.sector_lba(arm_lba),.sector_address(sector_address),.sector_data(sector_q),.sector_clock_enable(sector_clock_enable));
 reg [7:0] command;reg [1:0] channel;reg [11:0] count;
 wire take=rx_valid && rx_ready;wire payload=take && !rx_sof;
 wire user_byte=payload && channel==2;wire data_byte=payload && channel==0;
 wire mount_event=user_byte && command==8'h1c && count==0 && rx_data<4;
 wire bios_byte=data_byte && command==8'h54 && downloading;
 wire bios_index=file_index<=8'd2;
 // Explicit F3 / R03, or fifth file/image menu entry on positional firmware.
 // Keep the HD entry after BIOS + A + B + HD images; never alias BIOS slot2.
 wire hd_index=file_index==8'd3 || file_index==8'd5;
 wire [15:0] expected_bytes=loading_hd ? 16'd4096:16'd49152;
 wire [13:0] last_word=loading_hd ? 14'd1023:14'd12287;
 reg [7:0] file_index;reg downloading,download_bad,loading_hd;
 reg [15:0] byte_total;reg [1:0] pack_index;reg [31:0] packed_word;
 reg [31:0] crc,expected_crc;reg [13:0] word_index;
 reg [2:0] load_state;reg [1:0] verify_lane;reg [31:0] verify_word;
 localparam LIDLE=0,LWRITE=1,LWRITE_WAIT=2,LREAD=3,LREAD_WAIT=4,LCHECK=5;
 reg menu_reset,protect_off,b_protect_off,hd_protect_off;reg [31:0] incoming_status;reg status_frame;
 // The analog output follows the firmware's scandoubler_disable (mist.ini):
 // TV 15 kHz when it is set, VGA 31 kHz otherwise.
 reg firmware_tv;
 assign physical_tv=firmware_tv;
 reg [6:0] seed_index;
 assign rtc_seed_valid=!seed_index[6] && !reset;
 assign rtc_seed_address=seed_index[5:0];
 // The values that the PC1640 BIOS loads after the batteries are changed
 // (ROS 3.1, table at F000:C205), with two drives in byte 35. Byte 20 makes
 // the sum of bytes 20 to 63 AAh, as the BIOS checks. A 720K drive B needs
 // DOS configuration.
 function automatic [7:0] seed(input [5:0] a);
  case(a)
   6,7,8:seed=1;9:seed=8'h80;10:seed=8'h20;11:seed=2;13:seed=8'h80;
   16,17,18:seed=1;19:seed=8'h78;
   20:seed=8'hd6;21:seed=8'h0d;22:seed=8'h1c;23:seed=7;24:seed=8'h22;
   25,26,27,28:seed=8'hff;29:seed=8'h0d;30:seed=8'h1c;31:seed=8'h1b;32:seed=1;
   33,34:seed=10;35:seed=8'h60;36:seed=7;38,39:seed=8'he3;
   default:seed=0;
  endcase
 endfunction
 assign rtc_seed_data=seed(seed_index[5:0]);
 reg [15:0] sectors_a,sectors_b,sectors_hd;
 assign media_present=mounted_units[0];
 // Host media policy, independent of the historical board switches.
 // Bit 1 unlocks A:, bit 16 B: and bit 14 C:. All default protected.
 assign unit_write_protected={1'b0,!hd_protect_off,!b_protect_off,!protect_off} | ~mounted_units;
 assign write_protected=unit_write_protected[0];
 assign floppy_a_8spt=sectors_a==320 || sectors_a==640;
 // sectors_a is only ever 0, 320, 360, 400, 640 or 720: bit 8 marks the
 // single-sided sizes, and only 400 has both bit 8 and bit 4 set.
 assign floppy_a_10spt=sectors_a[8] && sectors_a[4];
 assign floppy_a_single_sided=sectors_a[8];
 // B takes a 720K image (80 cylinders) or a 360K one (40 cylinders).
 assign floppy_b_image_40=sectors_b==720;
 assign hd_media_sectors={16'b0,sectors_hd};
 assign hd_drive_type=sectors_hd==41820 ? 2'd2:2'd0;
 wire [15:0] requested_sectors=media_unit==0 ? sectors_a:media_unit==1 ? sectors_b:media_unit==2 ? sectors_hd:16'd1;
 assign bios_crc=~expected_crc;assign bios_bytes=byte_total;
 assign load_valid=(load_state==LWRITE || load_state==LREAD) && !reset;
 assign load_write=load_state==LWRITE;assign load_address=loading_hd ? (18'h32000+{4'b0,word_index}):word_index<14'd4096 ? (18'h3f000+{4'b0,word_index}):
     (18'h30000+{4'b0,word_index}-18'd4096);
 assign load_wdata=packed_word;assign load_be=4'hf;
 assign load_rsp_ready=load_state==LWRITE_WAIT || load_state==LREAD_WAIT;
 function automatic [31:0] crc_byte(input [31:0] c,input [7:0] d);
  reg [31:0] v;begin v=c^{24'b0,d};for(integer i=0;i<8;i=i+1)v=v[0] ? (v>>1)^32'hedb88320:v>>1;crc_byte=v;end
 endfunction
 wire [31:0] next_crc=crc_byte(crc,load_state==LCHECK ? verify_word[7:0]:rx_data);
 // Stall BIOS bytes until their word is committed. During the longer readback
 // pass keep serving ARM status/OSD/input traffic instead of filling the FIFO.
 wire key_ready;
 wire loader_byte=!rx_sof && channel==0 && (command==8'h53 || (command==8'h54 && downloading));
 assign time_valid=rx_valid && !rx_sof && channel==2 && command==8'h22;assign time_index=count[2:0];assign time_data=rx_data;
 assign rx_ready=((load_state==LIDLE || !loader_byte) && (rx_sof || channel!=2 || command!=8'h05 || key_ready)) && (!time_valid || time_ready);
 assign osd_write=payload && channel==1 && command[7:3]==5'b00100 && count<256;
 assign osd_address={command[2:0],count[7:0]};assign osd_data=rx_data;
 pc1640_mist_inputs inputs(.clk(clk),.reset(reset),.focus(osd_enabled),
  .key_valid(user_byte && command==8'h05),.key_data(rx_data),.key_ready(key_ready),.queue_overflow(),
  .joy_valid(user_byte && (command==8'h02 || command==8'h03) && count==0),.joy_index(command[0]),.joy_data(rx_data),
  .mouse_valid(user_byte && command==8'h04 && count<3),.mouse_index(count[1:0]),.mouse_data(rx_data),
  .event_valid(keyboard_event_valid),.event_ready(keyboard_event_ready),.event_code(keyboard_event_code),.event_pressed(keyboard_event_pressed),
  .joystick(keyboard_joystick),.mouse_buttons(keyboard_mouse_buttons),.x_step(mouse_x_step),.x_positive(mouse_x_positive),.y_step(mouse_y_step),.y_positive(mouse_y_positive));

 // One 512-byte, dual-clock cache. Port A has one address for both read/write;
 // the SCK port is read-only. No 360KiB FPGA RAM and no second SDRAM controller.
 reg [7:0] cache[0:511];reg [7:0] cache_q;
 reg cache_valid,cache_dirty;reg [31:0] cache_lba;reg [1:0] cache_unit;
 reg pending,pending_write;reg [31:0] pending_lba;reg [1:0] pending_unit;reg [8:0] pending_offset;reg [7:0] pending_data;
 reg [2:0] media_state;
 localparam MIDLE=0,MLOOK=1,MREAD_WAIT=2,MANSWER=3,MWRITE_WAIT=4;
 reg host_read,host_write,polled,acked,host_fault,sdinfo_ok;reg [24:0] image_size_low;reg image_too_large;wire [63:0] image_size={{39{image_too_large}},image_size_low};
 wire a_size_supported=image_size==163840 || image_size==184320 || image_size==204800 || image_size==327680 || image_size==368640;reg [3:0] info_count;
 reg [9:0] sector_count;reg sector_bad;
 reg flush_requested;
 wire fill_byte=user_byte && command==8'h17 && host_read && polled && acked && count<512;
 wire cache_store=media_state==MANSWER && pending_write && !host_write && !mount_event;
 wire cache_we=fill_byte || cache_store;
 wire [8:0] cache_a=fill_byte ? count[8:0]:pending_offset;
 always @(posedge clk)begin
  cache_q<=cache[cache_a];
  if(cache_we)cache[cache_a]<=fill_byte ? rx_data:pending_data;
 end
 always @(posedge sck)if(sector_clock_enable)sector_q<=cache[sector_address];
 assign arm_read=host_read;assign arm_write=host_write;assign arm_lba=cache_lba;assign arm_unit=cache_unit;
 assign media_ready=!pending && !media_rsp_valid && media_state==MIDLE && !flush_requested && !mount_event && !reset;
 assign media_deleted=0;
 // Images changed under a running program. A floppy disk takes a while to
 // change: the drive stays empty for EMPTY_CLOCKS, longer than DOS keeps
 // retrying, so that whatever was in progress on the old disk fails and
 // nothing of it reaches the new one. The hard disk does not answer until the
 // PC is restarted, because the system keeps its tables in memory.
 reg [1:0] taken_out,inserted;reg [$clog2(EMPTY_CLOCKS)-1:0] empty_timer;
 reg hd_changed,hd_used;
 wire refused=media_unit==2 && hd_changed;
 // A request waits for as long as the card takes: the firmware reads the card
 // between reading the request and answering it, so an answer can be late but
 // not lost, and one that was given up would reach the next request. The
 // controllers have their own time limits and drop an answer that comes after
 // them. A transfer that breaks the protocol fails its request and those that
 // follow, until the PC is restarted or an image is mounted. A sector carries
 // no address: one that comes before the firmware has asked for the request in
 // hand belongs to an earlier one and is not taken.
 task automatic media_fail;
  begin
   pending<=0;media_state<=MIDLE;
   media_rsp_valid<=pending || (media_rsp_valid && !media_rsp_ready);
   if(!media_rsp_valid)begin media_rdata<=0;media_error<=1;end
   host_read<=0;host_write<=0;polled<=0;acked<=0;cache_valid<=0;cache_dirty<=0;
  end
 endtask
 wire status_reset=frame_end && status_frame && ((incoming_status[0] && !menu_reset) || incoming_status[5]!=menu_status[5]);
 wire loader_reset=data_byte && command==8'h53 && count==0 && rx_data!=0;
 wire settings_mount=mount_event && rx_data==3 && sdinfo_ok && image_size==512;
 always @(posedge clk)begin
  if(reset)begin
   command<=0;channel<=0;count<=0;file_index<=0;downloading<=0;download_bad<=0;loading_hd<=0;hd_rom_ready<=0;hd_enabled<=0;adlib_enabled<=1;speaker_enabled<=1;firmware_tv<=0;
   byte_total<=0;pack_index<=0;packed_word<=0;crc<=32'hffffffff;expected_crc<=0;word_index<=0;
   load_state<=LIDLE;verify_lane<=0;verify_word<=0;bios_ready<=0;warm_reset<=0;settings_load<=0;run_enable<=0;
   management_error<=0;menu_status<=0;incoming_status<=0;status_frame<=0;menu_reset<=0;protect_off<=0;b_protect_off<=0;hd_protect_off<=0;seed_index<=0;osd_enabled<=0;
   mounted_units<=0;sectors_a<=0;sectors_b<=0;sectors_hd<=0;cache_valid<=0;cache_dirty<=0;cache_lba<=0;cache_unit<=0;pending<=0;pending_write<=0;pending_lba<=0;pending_unit<=0;pending_offset<=0;pending_data<=0;
   media_state<=MIDLE;host_read<=0;host_write<=0;polled<=0;acked<=0;host_fault<=0;sdinfo_ok<=0;image_size_low<=0;image_too_large<=0;info_count<=0;sector_count<=0;sector_bad<=0;
   media_rsp_valid<=0;media_rdata<=0;media_error<=0;flush_requested<=0;taken_out<=0;inserted<=0;empty_timer<=0;hd_changed<=0;hd_used<=0;
  end else begin
   warm_reset<=status_reset || loader_reset || (mount_event && rx_data==2) || settings_mount;
   settings_load<=settings_mount;
   run_enable<=bios_ready && seed_index[6] && !downloading && load_state==LIDLE && !menu_reset && !overflow;
   if(warm_reset)flush_requested<=1;
   if(|taken_out)begin
    if(32'(empty_timer)==EMPTY_CLOCKS-1)begin
     if(taken_out[0])mounted_units[0]<=inserted[0];
     if(taken_out[1])mounted_units[1]<=inserted[1];
     taken_out<=0;
    end else empty_timer<=empty_timer+1'b1;
   end
   if(machine_reset)begin hd_changed<=0;hd_used<=0;end
   if(machine_reset || mount_event)host_fault<=0;
   if(flush_requested && media_state==MIDLE && !pending && !media_rsp_valid)begin
    flush_requested<=0;
    if(cache_dirty)begin host_write<=1;polled<=0;acked<=0;media_state<=5;end
   end
   if(rtc_seed_valid && rtc_seed_ready)seed_index<=seed_index+1'b1;
   if(media_rsp_valid && media_rsp_ready)media_rsp_valid<=0;
   if(overflow)begin bios_ready<=0;download_bad<=1;management_error<=1;end
   if(load_valid && load_ready)load_state<=load_state==LWRITE ? LWRITE_WAIT:LREAD_WAIT;
   if(load_rsp_valid && load_rsp_ready)begin
    if(load_state==LWRITE_WAIT)begin load_state<=LIDLE;word_index<=word_index+1'b1;end
    else begin verify_word<=load_rdata;verify_lane<=0;load_state<=LCHECK;end
   end
   if(load_state==LCHECK)begin
    crc<=next_crc;verify_word<=verify_word>>8;verify_lane<=verify_lane+1'b1;
    if(verify_lane==3)begin
     if(word_index==last_word)begin
      load_state<=LIDLE;
      if(loading_hd)hd_rom_ready<=next_crc==expected_crc && !download_bad && !overflow;
      else bios_ready<=next_crc==expected_crc && !download_bad && !overflow;
      if(next_crc!=expected_crc)management_error<=1;
     end else begin word_index<=word_index+1'b1;load_state<=LREAD;end
    end
   end
   // Commit the whole status frame atomically, including the second byte.
   if(frame_end && status_frame)begin
    menu_status<=incoming_status;menu_reset<=incoming_status[0];protect_off<=incoming_status[1];hd_protect_off<=incoming_status[14];
    b_protect_off<=incoming_status[16];adlib_enabled<=!incoming_status[3];speaker_enabled<=!incoming_status[19];hd_enabled<=incoming_status[5];
    status_frame<=0;
   end
   if(take)begin
    if(rx_sof)begin
     command<=rx_data;channel<=rx_channel;count<=0;incoming_status<=status_frame ? incoming_status:menu_status;status_frame<=0;
     if(rx_channel==1 && rx_data[7:2]==6'b010000)osd_enabled<=rx_data[0];
     if(rx_channel==2 && rx_data==8'h16 && (host_read || host_write))polled<=1;
     if(rx_channel==2 && rx_data==8'h1d)begin image_size_low<=0;image_too_large<=0;info_count<=0;sdinfo_ok<=0;end
     if(rx_channel==2 && (rx_data==8'h17 || rx_data==8'h18))begin sector_count<=0;sector_bad<=0;end
    end else begin
     if(count!=4095)count<=count+1'b1;
     if(data_byte && command==8'h55 && count==0)file_index<=rx_data;
     // Native MiST firmware UIO_BUT_SW / CONF_SCANDOUBLER_DISABLE (bit4).
     if(user_byte && command==8'h01 && count==0)firmware_tv<=rx_data[4];
     if(data_byte && command==8'h53 && count==0)begin
      if(rx_data!=0)begin
       loading_hd<=hd_index;
       if(hd_index)hd_rom_ready<=0;else bios_ready<=0;
       downloading<=bios_index || hd_index;download_bad<=!(bios_index || hd_index);
       byte_total<=0;pack_index<=0;packed_word<=0;word_index<=0;crc<=32'hffffffff;
       if(!(bios_index || hd_index))management_error<=1;
      end else begin
       downloading<=0;
       if(downloading && !download_bad && byte_total==expected_bytes && pack_index==0 && !overflow)begin
        expected_crc<=crc;crc<=32'hffffffff;word_index<=0;load_state<=LREAD;
       end else begin if(loading_hd)hd_rom_ready<=0;else bios_ready<=0;management_error<=1;end
      end
     end
     if(bios_byte)begin
      if(byte_total>=expected_bytes)begin download_bad<=1;management_error<=1;end
      else begin
       byte_total<=byte_total+1'b1;crc<=next_crc;
       packed_word<={rx_data,packed_word[31:8]};pack_index<=pack_index+1'b1;
       if(pack_index==3)load_state<=LWRITE;
      end
     end
     if(user_byte && (command==8'h15 || command==8'h1e) && count<4)begin
      case(count[1:0])
       2'd0:incoming_status[7:0]<=rx_data;
       2'd1:incoming_status[15:8]<=rx_data;
       2'd2:incoming_status[23:16]<=rx_data;
       default:incoming_status[31:24]<=rx_data;
      endcase
      status_frame<=1;
     end
     if(user_byte && command==8'h23 && count==0 && (host_read || host_write) && polled)begin
      if(rx_data=={6'b0,cache_unit})acked<=1;
      else begin host_fault<=1;management_error<=1;media_fail();end
     end
     if(user_byte && command==8'h1d)begin
      if(count<3)image_size_low[count[1:0]*8+:8]<=rx_data;
      else if(count==3)begin image_size_low[24]<=rx_data[0];if(|rx_data[7:1])image_too_large<=1;end
      else if(count<8 && rx_data!=0)image_too_large<=1;
      if(count<16)info_count<=info_count+1'b1;
     end
     if(mount_event)begin
      if(rx_data==2 && hd_used)hd_changed<=1;
      // The XT disk controller enumerates fixed disks at POST, so an HD
      // mount, swap or eject restarts the PC; floppy swaps do not. The
      // settings file is read at a restart.
      // Native MiST sends the image's 64-bit size before its full-byte slot.
      // Other mounted units and their pending/held responses stay independent.
      case(rx_data)
       0:begin
        if(mounted_units[0] || taken_out[0])begin
         mounted_units[0]<=0;taken_out[0]<=1;inserted[0]<=sdinfo_ok && a_size_supported;
         empty_timer<=0;
        end else mounted_units[0]<=sdinfo_ok && a_size_supported;
        case(image_size)
         163840:sectors_a<=16'd320;184320:sectors_a<=16'd360;204800:sectors_a<=16'd400;
         327680:sectors_a<=16'd640;368640:sectors_a<=16'd720;
         default:sectors_a<=0;
        endcase
       end
       1:begin
        if(mounted_units[1] || taken_out[1])begin
         mounted_units[1]<=0;taken_out[1]<=1;inserted[1]<=sdinfo_ok && (image_size==737280 || image_size==368640);
         empty_timer<=0;
        end else mounted_units[1]<=sdinfo_ok && (image_size==737280 || image_size==368640);
        sectors_b<=image_size==737280 ? 1440:image_size==368640 ? 720:0;end
       2:begin mounted_units[2]<=sdinfo_ok && (image_size==10653696 || image_size==21411840);sectors_hd<=image_size==10653696 ? 20808:image_size==21411840 ? 41820:0;end
       default:mounted_units[3]<=settings_mount;
      endcase
      if(!sdinfo_ok || (image_size!=0 &&
       !(rx_data==0 && a_size_supported) &&
       !(rx_data==1 && (image_size==737280 || image_size==368640)) &&
       !(rx_data==2 && (image_size==10653696 || image_size==21411840)) && !settings_mount))management_error<=1;
      if((cache_valid && cache_unit==rx_data[1:0]) || (pending && pending_unit==rx_data[1:0]) ||
         ((host_read || host_write) && cache_unit==rx_data[1:0]))begin
       if(cache_dirty)management_error<=1; // the ARM has already replaced the file: the dirty sector is lost
       // A sector request is withdrawn: the firmware mounts images and serves
       // sectors in turn, never at once.
       media_fail();
      end
     end
     if(user_byte && (command==8'h17 || command==8'h18))begin
      if(sector_count<513)sector_count<=sector_count+1'b1;
      if(count>=512 || !polled || !acked || !(command==8'h17 ? host_read:host_write))sector_bad<=1;
     end
    end
   end
   if(frame_end)begin
    if(channel==2 && command==8'h1d)sdinfo_ok<=count==16 && !image_too_large;
    if(channel==2 && command==8'h17 && host_read && polled)begin
     if(acked && sector_count==512 && !sector_bad)begin host_read<=0;cache_valid<=1;media_state<=MLOOK;polled<=0;acked<=0;end
     else begin host_fault<=1;management_error<=1;media_fail();end
    end
    if(channel==2 && command==8'h18 && host_write && polled)begin
     if(acked && sector_count==512 && !sector_bad)begin
      host_write<=0;cache_dirty<=0;polled<=0;acked<=0;
      if(media_state==MWRITE_WAIT)begin media_rsp_valid<=1;media_rdata<=0;media_error<=0;pending<=0;media_state<=MIDLE;end
      else if(media_state==5)media_state<=MIDLE;
      else begin cache_lba<=pending_lba;cache_unit<=pending_unit;host_read<=1;cache_valid<=0;media_state<=MREAD_WAIT;end
     end else begin host_fault<=1;management_error<=1;media_fail();end
    end
   end
   if(media_valid && media_ready)begin
    pending<=1;pending_write<=media_write;pending_lba<=media_lba;pending_unit<=media_unit;pending_offset<=media_offset;pending_data<=media_wdata;media_state<=MLOOK;
    if(host_fault || !mounted_units[media_unit] || media_lba>={16'b0,requested_sectors} || media_mark_deleted ||
       refused || (media_write && media_offset==0 && unit_write_protected[media_unit]))begin
     pending<=0;media_rsp_valid<=1;media_rdata<=0;media_error<=1;media_state<=MIDLE;
    end else if(media_unit==2)hd_used<=1;
   end
   if(media_state==MLOOK && !mount_event)begin
    if(cache_valid && cache_unit==pending_unit && cache_lba==pending_lba)media_state<=MANSWER;
    else begin
     polled<=0;acked<=0;media_state<=MREAD_WAIT;
     if(cache_dirty)host_write<=1;
     else begin cache_lba<=pending_lba;cache_unit<=pending_unit;host_read<=1;cache_valid<=0;end
    end
   end
   if(media_state==MANSWER && !mount_event)begin
    if(pending_write)begin
     cache_dirty<=1;
     if(pending_offset==511)begin host_write<=1;polled<=0;acked<=0;media_state<=MWRITE_WAIT;end
     else begin pending<=0;media_rsp_valid<=1;media_rdata<=0;media_error<=0;media_state<=MIDLE;end
    end else begin pending<=0;media_rsp_valid<=1;media_rdata<=cache_q;media_error<=0;media_state<=MIDLE;end
   end
  end
 end
`ifndef SYNTHESIS
 always @(posedge clk)if(!reset)assert(sectors_a==0 || sectors_a==320 || sectors_a==360 || sectors_a==400 || sectors_a==640 || sectors_a==720)else $fatal(1,"A geometry encoding invariant");
`endif
endmodule
