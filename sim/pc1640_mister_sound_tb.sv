// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// The MiSTer sound cards in the expansion slots (pc1640_mister_sound): decode
// of the AdLib and Sound Blaster ports on the one OPL2, the DSP image store,
// and the DSP microcontroller (JT8051) running a small test program instead
// of the DSP firmware: it answers the reset with AAh, asks for one DMA byte,
// plays it on the DAC and raises its interrupt. The MPU-401 at 330h: off (no
// decode, no IRQ), UART mode (3Fh acknowledged with FEh and IRQ 3), a data
// byte on MIDI OUT at 31,250 baud, and no byte sent outside UART mode. The
// Sound Blaster interrupts on IRQ 7 by default and requests DMA on channel
// 1 only: a request on any other channel stops the bench at once. A
// machine reset waits for an open transfer.
// The image (sound_image.hex, made by tools/test_mister_sound.py) carries
// four bytes that give it the CRC-32 of the DSP 2.02 image; it is not the
// DSP firmware. Functional simulation only.
`timescale 1ns/1ps
module pc1640_mister_sound_tb;
 reg clk=0;
 always #10.416 clk=~clk;
 reg power_reset=1,system_reset=0;
 reg [1:0] sound_mode=0,sb_irq_select=0;reg sb_base_240=0,image_201=0,mpu_enabled=0;
 reg load_hold=0,load_start=0,load_write=0,load_finish=0;reg [12:0] load_addr=0;reg [7:0] load_data=0;
 wire image_valid,load_error;
 reg io_valid=0,io_write=0,io_rsp_ready=1;reg [15:0] io_address=0;reg [7:0] io_wdata=0;
 wire io_ready,io_rsp_valid;wire [7:0] io_rdata;
 reg dma_valid=0,dma_write=0;reg [1:0] dma_channel=0;reg [7:0] dma_wdata=0;
 wire dma_ready,dma_rsp_valid,dma_error;wire [7:0] dma_rdata;
 wire [7:0] irq;wire [3:0] drq;
 wire midi_tx,midi_active;
 wire signed [15:0] audio_pcm;
 pc1640_mister_sound dut(.clk(clk),.power_reset(power_reset),.system_reset(system_reset),
  .sound_mode(sound_mode),.sb_irq_select(sb_irq_select),.sb_base_240(sb_base_240),
  .dsp_image_201(image_201),.mpu_enabled(mpu_enabled),.dsp_load_hold(load_hold),.dsp_load_start(load_start),.dsp_load_write(load_write),
  .dsp_load_finish(load_finish),.dsp_load_addr(load_addr),.dsp_load_data(load_data),.dsp_image_valid(image_valid),.dsp_load_error(load_error),
  .io_valid(io_valid),.io_ready(io_ready),.io_write(io_write),.io_address(io_address),.io_wdata(io_wdata),
  .io_rsp_valid(io_rsp_valid),.io_rsp_ready(io_rsp_ready),.io_rdata(io_rdata),
  .dma_valid(dma_valid),.dma_ready(dma_ready),.dma_write(dma_write),.dma_channel(dma_channel),.dma_wdata(dma_wdata),
  .dma_rsp_valid(dma_rsp_valid),.dma_rsp_ready(1'b1),.dma_rdata(dma_rdata),.dma_error(dma_error),
  .drq(drq),.irq(irq),.midi_tx(midi_tx),.midi_active(midi_active),.midi_rx(1'b1),
  .board_sample(16'sd0),.audio_pcm(audio_pcm));
 // Negative control for the whole run: the Sound Blaster never requests
 // DMA on channel 0, 2 or 3.
 always @(posedge clk)if(!power_reset && (drq[3] || drq[2] || drq[0]))$fatal(1,"DMA request outside channel 1: %b",drq);
 reg [7:0] image[4096];
 task automatic cycles(input int count);
  repeat(count)@(negedge clk);
 endtask
 // One I/O cycle; returns the byte read and whether no card decoded it.
 task automatic io(input logic wr,input logic [15:0] port,input logic [7:0] data,output logic [7:0] value,output logic open);
  io_address=port;io_write=wr;io_wdata=data;io_valid=1;#1;
  while(!io_ready)begin cycles(1);#1;end
  open=dut.decoded==0;cycles(1);io_valid=0;
  while(!io_rsp_valid)cycles(1);
  value=io_rdata;cycles(1);
 endtask
 // One DMA transfer to the device; returns its error flag.
 task automatic dma(input logic [1:0] channel,input logic [7:0] data,output logic error);
  dma_channel=channel;dma_write=1;dma_wdata=data;dma_valid=1;#1;
  while(!dma_ready)begin cycles(1);#1;end
  cycles(1);dma_valid=0;
  while(!dma_rsp_valid)cycles(1);
  error=dma_error;cycles(1);
 endtask
 task automatic load(input int bytes);
  load_hold=1;cycles(4);load_start=1;cycles(1);load_start=0;
  for(int i=0;i<bytes;i++)begin load_addr=13'(i);load_data=image[i];load_write=1;cycles(1);load_write=0;cycles(1);end
  load_finish=1;cycles(1);load_finish=0;cycles(1);load_hold=0;cycles(2);
 endtask
 logic [7:0] v;logic o,e;
 int checks=0;
 initial begin
  $readmemh("sound_image.hex",image);
  cycles(4);power_reset=0;cycles(8);
  // No card: nothing is decoded and every port reads FFh.
  io(0,16'h0388,0,v,o);assert(o && v==8'hff)else $fatal(1,"no card 388h");
  io(0,16'h0228,0,v,o);assert(o && v==8'hff)else $fatal(1,"no card 228h");
  io(0,16'h022e,0,v,o);assert(o && v==8'hff)else $fatal(1,"no card 22Eh");
  dma(2'd1,8'h00,e);assert(e)else $fatal(1,"DMA channel 1 answered without a card");
  checks+=4;
  // AdLib: only 388h-389h.
  sound_mode=1;cycles(40);
  io(0,16'h0388,0,v,o);assert(!o && v!=8'hff)else $fatal(1,"AdLib status %h",v);
  io(1,16'h0389,8'h00,v,o);assert(!o)else $fatal(1,"AdLib 389h");
  io(0,16'h0228,0,v,o);assert(o)else $fatal(1,"AdLib mode decodes 228h");
  io(0,16'h022c,0,v,o);assert(o)else $fatal(1,"AdLib mode decodes the DSP");
  checks+=4;
  // Sound Blaster without an image: the DSP stays in reset.
  sound_mode=2;cycles(4);
  io(0,16'h0228,0,v,o);assert(!o && v!=8'hff)else $fatal(1,"SB FM status at 228h");
  io(0,16'h0229,0,v,o);assert(!o)else $fatal(1,"SB FM 229h");
  io(0,16'h0388,0,v,o);assert(!o && v!=8'hff)else $fatal(1,"SB FM status at 388h");
  io(0,16'h0220,0,v,o);assert(o)else $fatal(1,"C/MS port decoded");
  io(0,16'h022c,0,v,o);assert(!o && v[7])else $fatal(1,"DSP write status in reset %h",v);
  io(0,16'h022e,0,v,o);assert(!o && !v[7])else $fatal(1,"DSP read status in reset %h",v);
  io(0,16'h062e,0,v,o);assert(!o)else $fatal(1,"ten-line alias of 22Eh");
  io(0,16'h0330,0,v,o);assert(o && !midi_active)else $fatal(1,"MPU-401 decoded while off");
  io(1,16'h0331,8'h3f,v,o);assert(o && irq==0 && midi_tx)else $fatal(1,"MPU-401 answered while off");
  checks+=9;
  // A short image and one with the other version's CRC are refused; the
  // full image is kept.
  load(4095);assert(load_error && !image_valid)else $fatal(1,"short image accepted");
  image_201=1;load(4096);assert(load_error && !image_valid)else $fatal(1,"image with the 2.01 CRC accepted");
  image_201=0;load(4096);assert(!load_error && image_valid)else $fatal(1,"2.02 CRC image refused");
  checks+=3;
  // DSP reset: 1 then 0 to 226h, then AAh in the read data port.
  io(1,16'h0226,1,v,o);cycles(10);io(1,16'h0226,0,v,o);
  begin
   int n=0;
   do begin io(0,16'h022e,0,v,o);n++;end while(!v[7] && n<2000);
   assert(v[7])else $fatal(1,"DSP never answered the reset");
  end
  io(0,16'h022a,0,v,o);assert(!o && v==8'haa)else $fatal(1,"DSP reset answer %h",v);
  checks+=2;
  // One DMA byte on channel 1, played on the DAC, then IRQ 7.
  begin
   int n=0;
   while(!drq[1] && n<20000)begin cycles(1);n++;end
  end
  assert(drq==4'b0010)else $fatal(1,"DRQ1 %b",drq);
  // While the request is pending, a transfer on channel 3 is not the Sound
  // Blaster's and leaves the request on channel 1 (negative control).
  dma(2'd3,8'h00,e);assert(e)else $fatal(1,"SB took a transfer on channel 3");
  assert(drq==4'b0010 && dut.sb_drq)else $fatal(1,"SB request lost or moved: %b",drq);
  checks+=2;
  dma(2'd1,8'h5a,e);assert(!e)else $fatal(1,"SB DMA error");
  cycles(2);assert(drq==0)else $fatal(1,"DRQ1 stays after the transfer");
  begin
   int n=0;
   while(irq==0 && n<20000)begin cycles(1);n++;end
  end
  assert(irq==8'h80)else $fatal(1,"IRQ7 (default) %b",irq);
  // The DAC (5Ah: -38 x 256) at half scale, added to the FM at half scale.
  assert(dut.sb_sample==-16'sd9728)else $fatal(1,"DAC %0d",dut.sb_sample);
  #1 assert(audio_pcm==(dut.fm_sample>>>1)-16'sd4864)else $fatal(1,"mix %0d with FM %0d",audio_pcm,dut.fm_sample);
  io(0,16'h022e,0,v,o);cycles(4);
  assert(irq==0)else $fatal(1,"IRQ not acknowledged by 22Eh");
  checks+=7;
  // DMA on a channel that is not the Sound Blaster's has no device.
  dma(2'd3,8'h00,e);assert(e)else $fatal(1,"DMA channel 3 answered with the SB on 1");
  checks+=1;
  // IRQ line choice: menu codes 0 7, 1 5, 2 3, 3 7.
  sb_irq_select=1;#1 assert(dut.sb_irq_line==8'h20)else $fatal(1,"code 1 not IRQ5");
  sb_irq_select=2;#1 assert(dut.sb_irq_line==8'h08)else $fatal(1,"code 2 not IRQ3");
  sb_irq_select=3;#1 assert(dut.sb_irq_line==8'h80)else $fatal(1,"code 3 not IRQ7");
  checks+=3;
  // Base 240h.
  sb_irq_select=2;cycles(2);
  sb_base_240=1;cycles(2);
  io(0,16'h0248,0,v,o);assert(!o)else $fatal(1,"FM at 248h");
  io(0,16'h022e,0,v,o);assert(o)else $fatal(1,"22Eh decoded at base 240h");
  io(0,16'h024c,0,v,o);assert(!o)else $fatal(1,"DSP at 24Ch");
  checks+=3;
  // MPU-401 at 330h, IRQ 3.
  sb_irq_select=0;mpu_enabled=1;cycles(4);
  assert(midi_active && midi_tx)else $fatal(1,"MPU-401 not active");
  io(0,16'h0331,0,v,o);assert(!o && v==8'hbf)else $fatal(1,"MPU-401 idle status %h",v);
  io(0,16'h0730,0,v,o);assert(!o)else $fatal(1,"ten-line alias of 330h");
  // Outside UART mode a data byte is not sent (negative control).
  io(1,16'h0330,8'h55,v,o);
  repeat(1536*12)begin cycles(1);assert(midi_tx)else $fatal(1,"MIDI OUT outside UART mode");end
  io(1,16'h0331,8'h3f,v,o);cycles(2);
  assert(irq==8'h08)else $fatal(1,"IRQ3 after 3Fh: %b",irq);
  io(0,16'h0331,0,v,o);assert(!v[7])else $fatal(1,"MPU-401 DSR* after 3Fh %h",v);
  io(0,16'h0330,0,v,o);assert(v==8'hfe)else $fatal(1,"MPU-401 acknowledge %h",v);
  cycles(2);assert(irq==0)else $fatal(1,"IRQ3 stays after DATAPORT read");
  // A byte to DATAPORT: start bit, 8 data bits LSB first, stop bit, 1536
  // clocks (31,250 baud at 48 MHz) each, sampled in the middle.
  io(1,16'h0330,8'h93,v,o);
  begin
   int n=0;logic [9:0] frame;
   while(midi_tx && n<10000)begin cycles(1);n++;end
   assert(!midi_tx)else $fatal(1,"no start bit");
   cycles(768);
   for(int b=0;b<10;b++)begin frame[b]=midi_tx;if(b<9)cycles(1536);end
   assert(frame=={1'b1,8'h93,1'b0})else $fatal(1,"MIDI frame %b",frame);
   cycles(1536);assert(midi_tx)else $fatal(1,"line not idle after the stop bit");
  end
  // FFh leaves UART mode without an acknowledge.
  io(1,16'h0331,8'hff,v,o);cycles(2);
  assert(irq==0)else $fatal(1,"acknowledge on leaving UART mode");
  mpu_enabled=0;cycles(2);
  assert(!midi_active)else $fatal(1,"MPU-401 stays active");
  checks+=12;
  // A machine reset while a transfer is open waits for its answer; the
  // image survives the reset.
  io_rsp_ready=0;io_address=16'h0388;io_write=0;io_valid=1;#1;
  while(!io_ready)begin cycles(1);#1;end
  cycles(1);io_valid=0;system_reset=1;cycles(20);
  assert(!dut.card_reset && io_rsp_valid)else $fatal(1,"reset during an open transfer");
  io_rsp_ready=1;cycles(2);
  assert(dut.card_reset)else $fatal(1,"no reset after the transfer");
  system_reset=0;cycles(4);
  assert(image_valid)else $fatal(1,"image lost at machine reset");
  checks+=3;
  $display("{\"passed\":true,\"checks\":%0d}",checks);
  $finish;
 end
endmodule
