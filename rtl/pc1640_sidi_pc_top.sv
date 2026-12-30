// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Top level of the PC1640 core for the SiDi board (Cyclone IV EP4CE22).
module pc1640_sidi_pc_top #(parameter bit FONT_CACHE=1,parameter bit OUTPUT_CONVERTER=0,parameter bit MEMORY96=0)(
 input wire CLOCK_27,SPI_SCK,SPI_DI,SPI_SS2,SPI_SS3,CONF_DATA0,
 inout wire SPI_DO,input wire UART_RXD,output wire UART_TXD,
 output wire [12:0] SDRAM_A,output wire [1:0] SDRAM_BA,
 output wire SDRAM_nCS,SDRAM_nRAS,SDRAM_nCAS,SDRAM_nWE,SDRAM_CKE,SDRAM_CLK,SDRAM_DQML,SDRAM_DQMH,
 inout wire [15:0] SDRAM_DQ,
 output wire [5:0] VGA_R,VGA_G,VGA_B,output wire VGA_HS,VGA_VS,LED,AUDIO_L,AUDIO_R
);
 wire clk,forwarded,locked,memory_clk,capture_clk;
 pc1640_sidi_pll #(.FORWARDED_PS(MEMORY96 ? 7000:OUTPUT_CONVERTER ? 9259:10706),.MEMORY96(MEMORY96)) pll(.clock_27(CLOCK_27),.service(clk),.forwarded(forwarded),.locked(locked),.memory_clk(memory_clk),.capture_clk(capture_clk));
 reg [2:0] release_pipe=0;
 always @(posedge clk or negedge locked)
  if(!locked)release_pipe<=0;else release_pipe<={release_pipe[1:0],1'b1};
 wire cold_reset=!release_pipe[2];
 wire [15:0] dq_o,dq_i;wire dq_oe;wire [1:0] sd_dqm;
 pc1640_sdram_phy phy(.clk(capture_clk),.forwarded(forwarded),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i),.SDRAM_DQ(SDRAM_DQ),.SDRAM_CLK(SDRAM_CLK));
 assign SDRAM_DQML=sd_dqm[0];assign SDRAM_DQMH=sd_dqm[1];
 wire audio_dac;
 wire miso,initialized,bios_ready,management_error,fault;
 // Return no core ID until SDRAM is initialized. Native ARM probes precede ROM
 // upload. MISO is shared with SD, so every unselected cycle is high impedance.
 assign SPI_DO=!cold_reset && initialized && (!SPI_SS2 || !SPI_SS3 || !CONF_DATA0) ? miso:1'bz;
 wire physical_tv,video_clk,video_reset,vga,separate_hsync,composite_hsync;
 generate if(OUTPUT_CONVERTER)begin:with_output
 pc1640_output_clock output_clock(.clock_27(CLOCK_27),.service_clk(clk),.cold_reset(cold_reset),.tv(physical_tv),.video_clk(video_clk),.video_reset(video_reset),.vga(vga));
 end else begin:without_output
 assign video_clk=clk;assign video_reset=cold_reset;assign vga=0;
 end endgenerate
 assign VGA_HS=OUTPUT_CONVERTER ? separate_hsync:composite_hsync;
 pc1640_sidi_service #(.FONT_CACHE(FONT_CACHE),.OUTPUT_CONVERTER(OUTPUT_CONVERTER),.MEMORY96(MEMORY96)) system(
  .clk(clk),.memory_clk(memory_clk),.cold_reset(cold_reset),
  .video_clk(video_clk),.video_reset(video_reset),.vga(vga),.physical_tv(physical_tv),.separate_hsync(separate_hsync),
  .spi_sck(SPI_SCK),.spi_mosi(SPI_DI),.spi_ss2_n(SPI_SS2),.spi_ss3_n(SPI_SS3),.spi_ss4_n(CONF_DATA0),.spi_miso(miso),
  .uart_sin(UART_RXD),.uart_sout(UART_TXD),
  .speaker(),.audio_dac(audio_dac),.audio_pcm(),.bios_ready(bios_ready),.management_error(management_error),.fault(fault),.video_error(),.initialized(initialized),
  .red(VGA_R),.green(VGA_G),.blue(VGA_B),.csync_n(composite_hsync),.vsync_n(VGA_VS),
  .sd_address(SDRAM_A),.sd_bank(SDRAM_BA),.sd_cs_n(SDRAM_nCS),.sd_ras_n(SDRAM_nRAS),.sd_cas_n(SDRAM_nCAS),
  .sd_we_n(SDRAM_nWE),.sd_cke(SDRAM_CKE),.sd_dqm(sd_dqm),.dq_o(dq_o),.dq_oe(dq_oe),.dq_i(dq_i));
 assign AUDIO_L=audio_dac && !cold_reset;assign AUDIO_R=audio_dac && !cold_reset;
 // Board diagnostic, outside the emulated PC1640: the LED is lit steadily
 // on a fault, a host error, or while no BIOS is loaded. Video underflow is
 // not a fault.
 assign LED=fault || management_error || !bios_ready;
endmodule
