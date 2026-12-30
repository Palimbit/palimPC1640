// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// MiSTer menu. The status bits are the same as on the SiDi menu, but for
// the sound cards, which only MiSTer has:
//  33:32 Sound card          34 SB port                36:35 SB IRQ
//  37 reserved              38 MPU-401                39 SB DSP version
//  29 8087                  41:40 Analog output
// MiSTer does not use bit 3, the SiDi's AdLib. Bit 6 is reserved; Drive B
// is bits 28:27 on both boards. Bits 21:20 are reserved on both boards;
// the SiDi does not use bit 29.
// Menu mask: H0 Floppy B 720K, H1 Hard disk C:, H2 Floppy B 360K; the two
// drive B lines mount the same image slot, S1.
`include "build_id.v"
`include "pc1640_about.vh"
`define PC1640_ABOUT_LINE "P5-,"
`define PC1640_ABOUT_BOARD "MiSTer"
`define PC1640_ABOUT_THIRD_PARTY "JTOPL2/JT8051 by Jotego"
`define PC1640_ABOUT_GAP "P5-;",
// The second field makes MiSTer offer UART mode in its system menu: the
// serial port, up to its 115,200 baud, and MIDI for the MPU-401.
localparam CONF_STR={
 "PC1640;UART115200:57600:38400:19200:9600:4800:2400:1200:300,MIDI;",
 "S0,IMG,Floppy A 360K;",
 "H0S1,IMG,Floppy B 720K;",
 "H2S1,IMG,Floppy B 360K;",
 "H1S2,HDFHD2IMG,Hard disk C:;",
 "P1,Machine;",
 "P1F0,ROM,Load BIOS;",
 "P1O[9:7],Language,English,German,French,Spanish,Danish,Swedish,Italian,Diagnostic;",
 "P1O[13:12],Monitor,ECD350,ECD200,CD80,MD80;",
 "P1O[11:10],IGA font,English,Danish,Portuguese,Greek;",
 "P1O[15],EMS 2 MB,Off,On;",
 "P1O[29],8087,No,Yes;",
 "P1O[2],Video memory speed,Original,Fast;",
 "P1SC3,NVR,Settings file;",
 "P2,Drives;",
 "P2O[28:27],Drive B,720K,360K,Off;",
 "P2O[5],HD controller,Off,On;",
 "P2O[1],Protect A,On,Off;",
 "P2O[16],Protect B,On,Off;",
 "P2O[14],Protect C,On,Off;",
 "P2O[26],Disk timing,Original,Fast;",
 "P2F3,ROM,HD controller ROM;",
 "P3,Video;",
 "P3O[41:40],Analog output,VGA scaler,TV 15 kHz,VGA 800x600;",
 "P3O[17],TV rate,PAL 50 Hz,60 Hz;",
 "P3O[18],TV framing,Safe,Full;",
 "P4,Audio;",
 "P4O[19],Speaker,On,Off;",
 "P4O[33:32],Sound card,AdLib,None,Sound Blaster;",
 "P4O[34],SB port,220h,240h;",
 "P4O[36:35],SB IRQ,7,5,3;",
 "P4O[39],SB DSP version,2.02,2.01;",
 "P4F5,ROMBIN,Load DSP firmware;",
 "P4O[38],MPU-401 330h,Off,On;",
 "P4O[4],Drive sounds,Off,On;",
 "P4O[23:22],Floppy volume,Normal,High,Low,Off;",
 "P4O[25:24],HD volume,Normal,High,Low,Off;",
 "P5,About;",
 `PC1640_ABOUT_HEAD,
 `PC1640_ABOUT_SOUNDS,
 "P5-,MiSTer framework: Sorgelig;",
 `PC1640_ABOUT_README,
 `PC1640_ABOUT_TAIL,
 "R[0],Reset;",
 "V,v",`BUILD_DATE
};
