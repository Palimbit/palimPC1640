// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Sound cards in the expansion slots of the PC1640 (MiSTer only). The main
// board gives the slots every I/O cycle it does not decode itself, and DMA
// channel 1; channel 3 is the fixed disk controller's.
//
// sound_mode 0 is no card, 1 an AdLib (OPL2 at 388h-389h), 2 or 3 a Sound
// Blaster 2.0: its DSP (pc1640_mister_sound_blaster) at base+6/A/C/E, base
// 220h or 240h, its FM at base+8/9 and 388h-389h, both on the one OPL2 of
// pc1640_adlib; 8-bit DMA on channel 1, IRQ 7, 5 or 3 (sb_irq_select 0,
// 1, 2; 3 is 7). The C/MS chips at base+0..3 are not fitted. An MPU-401 in
// UART mode
// (pc1640_mister_mpu401) at 330h-331h interrupts on IRQ 3. Ten address
// lines are decoded, as on the XT bus; a cycle no card decodes reads FFh.
//
// The cards are reset with the machine (system_reset, the bus RESET DRV)
// once no transfer to them is in progress; the DSP image survives it and is
// lost only at power_reset. The audio output adds the FM at half scale and
// the Sound Blaster DAC at half scale (a full-scale 8-bit sample is
// +-16384) to the main board's sound (board_sample); only the final sum
// saturates.
module pc1640_mister_sound #(
 parameter integer CLOCK_HZ=48000000
)(
 input wire clk,power_reset,system_reset,
 input wire [1:0] sound_mode,sb_irq_select,input wire sb_base_240,dsp_image_201,mpu_enabled,
 input wire dsp_load_hold,dsp_load_start,dsp_load_write,dsp_load_finish,input wire [12:0] dsp_load_addr,input wire [7:0] dsp_load_data,
 output wire dsp_image_valid,dsp_load_error,
 // Expansion I/O: one transfer at a time.
 input wire io_valid,output wire io_ready,input wire io_write,input wire [15:0] io_address,input wire [7:0] io_wdata,
 output wire io_rsp_valid,input wire io_rsp_ready,output wire [7:0] io_rdata,
 // DMA transfers on the channel the main board leaves to the slots.
 input wire dma_valid,output wire dma_ready,input wire dma_write,input wire [1:0] dma_channel,input wire [7:0] dma_wdata,
 output wire dma_rsp_valid,input wire dma_rsp_ready,output wire [7:0] dma_rdata,output wire dma_error,
 output wire [3:0] drq,output wire [7:0] irq,
 output wire midi_tx,midi_active,input wire midi_rx,
 input wire signed [15:0] board_sample,output wire signed [15:0] audio_pcm
);
 // Card reset: only while no transfer is accepted and unanswered; the bus
 // takes nothing during it.
 reg card_reset,io_open,dma_open;
 wire idle=!io_valid && !io_open && !dma_valid && !dma_open;
 always @(posedge clk)begin
  if(power_reset)begin card_reset<=1;io_open<=0;dma_open<=0;end
  else begin
   card_reset<=system_reset && idle;
   if(io_valid && io_ready)io_open<=1;else if(io_rsp_valid && io_rsp_ready)io_open<=0;
   if(dma_valid && dma_ready)dma_open<=1;else if(dma_rsp_valid && dma_rsp_ready)dma_open<=0;
  end
 end
 // Ten address lines are decoded; A15-A10 do not reach the cards.
 /* verilator lint_off UNUSEDSIGNAL */ wire [15:0] address_lines=io_address; /* verilator lint_on UNUSEDSIGNAL */
 wire [9:0] port=address_lines[9:0];
 wire fm_on=sound_mode!=0;
 wire sb_on=sound_mode[1];
 wire [5:0] sb_page=sb_base_240 ? 6'h24:6'h22;
 wire fm_port=fm_on && (port[9:1]==9'h1c4 || (sb_on && port[9:4]==sb_page && port[3:1]==3'b100));
 wire sb_port,mpu_port;
 wire fm_ready,fm_reply,sb_ready,sb_reply,mpu_ready,mpu_reply;wire [7:0] fm_data,sb_data,mpu_data;
 reg open_reply;
 localparam [1:0] OPEN=0,FM=1,SB=2,MPU=3;
 wire [1:0] decoded=fm_port ? FM:sb_port ? SB:mpu_port ? MPU:OPEN;
 reg [1:0] owner;
 wire bus_ready=decoded==FM ? fm_ready:decoded==SB ? sb_ready:decoded==MPU ? mpu_ready:!open_reply;
 assign io_ready=!card_reset && !io_open && bus_ready;
 wire take=io_valid && io_ready;
 assign io_rsp_valid=owner==FM ? fm_reply:owner==SB ? sb_reply:owner==MPU ? mpu_reply:open_reply;
 assign io_rdata=owner==FM ? fm_data:owner==SB ? sb_data:owner==MPU ? mpu_data:8'hff;
 always @(posedge clk)begin
  if(power_reset)begin owner<=OPEN;open_reply<=0;end
  else begin
   if(take)owner<=decoded;
   if(open_reply && io_rsp_ready && owner==OPEN)open_reply<=0;
   if(take && decoded==OPEN)open_reply<=1;
  end
 end
 wire signed [15:0] fm_sample;
 /* verilator lint_off UNUSEDSIGNAL */ wire fm_sample_valid,fm_cen,fm_write; /* verilator lint_on UNUSEDSIGNAL */
 pc1640_adlib fm(.clk(clk),.reset(card_reset),.enabled(fm_on),
  .valid(take && decoded==FM),.ready(fm_ready),.write(io_write),.address(port[0]),.wdata(io_wdata),
  .rsp_valid(fm_reply),.rsp_ready(io_rsp_ready && owner==FM),.rdata(fm_data),.pcm(fm_sample),.sample(fm_sample_valid),
  .cen_probe(fm_cen),.write_probe(fm_write));
 // DMA: channel 1 is the Sound Blaster's; any other channel has no device.
 wire sb_dma=sb_on && dma_channel==2'd1;
 wire sb_dma_ready,sb_dma_reply,sb_drq,sb_irq,mpu_irq;wire [7:0] sb_dma_data;
 reg empty_dma_reply,dma_owner_sb;
 assign dma_ready=!card_reset && !dma_open && (sb_dma ? sb_dma_ready:!empty_dma_reply);
 wire dma_take=dma_valid && dma_ready;
 assign dma_rsp_valid=dma_owner_sb ? sb_dma_reply:empty_dma_reply;
 assign dma_rdata=dma_owner_sb ? sb_dma_data:8'hff;
 assign dma_error=!dma_owner_sb;
 always @(posedge clk)begin
  if(power_reset)begin empty_dma_reply<=0;dma_owner_sb<=0;end
  else begin
   if(dma_take)dma_owner_sb<=sb_dma;
   if(empty_dma_reply && dma_rsp_ready && !dma_owner_sb)empty_dma_reply<=0;
   if(dma_take && !sb_dma)empty_dma_reply<=1;
  end
 end
 wire signed [15:0] sb_sample;
 pc1640_mister_sound_blaster #(.CLOCK_HZ(CLOCK_HZ)) blaster(.clk(clk),.power_reset(power_reset),.reset(card_reset),
  .enabled(sb_on),.base_240(sb_base_240),.image_201(dsp_image_201),
  .load_hold(dsp_load_hold),.load_start(dsp_load_start),.load_write(dsp_load_write),.load_finish(dsp_load_finish),
  .load_addr(dsp_load_addr),.load_data(dsp_load_data),.image_valid(dsp_image_valid),.load_error(dsp_load_error),
  .io_address(port),.selected(sb_port),.io_valid(take && decoded==SB),.io_write(io_write),.io_wdata(io_wdata),
  .io_ready(sb_ready),.io_rsp_valid(sb_reply),.io_rsp_ready(io_rsp_ready && owner==SB),.io_rdata(sb_data),
  .drq(sb_drq),.dma_valid(dma_take && sb_dma),.dma_write(dma_write),.dma_wdata(dma_wdata),.dma_ready(sb_dma_ready),
  .dma_rsp_valid(sb_dma_reply),.dma_rsp_ready(dma_rsp_ready && dma_owner_sb),.dma_rdata(sb_dma_data),
  .irq(sb_irq),.pcm(sb_sample));
 assign drq={2'b00,sb_on && sb_drq,1'b0};
 wire [7:0] sb_irq_line=sb_irq_select==1 ? 8'h20:sb_irq_select==2 ? 8'h08:8'h80;
 assign irq=(sb_on && sb_irq ? sb_irq_line:8'h00) | {4'b0,mpu_irq,3'b0};
 pc1640_mister_mpu401 #(.CLOCK_HZ(CLOCK_HZ)) midi(.clk(clk),.reset(card_reset),.enabled(mpu_enabled),
  .io_address(port),.selected(mpu_port),.io_valid(take && decoded==MPU),
  .io_write(io_write),.io_wdata(io_wdata),.io_ready(mpu_ready),.io_rsp_valid(mpu_reply),.io_rsp_ready(io_rsp_ready && owner==MPU),
  .io_rdata(mpu_data),.irq(mpu_irq),.midi_tx(midi_tx),.active(midi_active),.midi_rx(midi_rx));
 pc1640_mister_audio_mix mixer(.fm_enable(fm_on),.board_sample(board_sample),.fm_sample(fm_sample),.sb_sample(sb_sample),.mixed(audio_pcm));
endmodule
