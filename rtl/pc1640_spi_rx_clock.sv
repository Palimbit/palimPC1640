// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Keep the receive fanout on a global network, independently of the short
// clock branch feeding the MISO output register. No divider or gated clock.
module pc1640_spi_rx_clock(input wire source,output wire receive);
`ifdef PC1640_ALTERA_SPI_CLOCK
 altclkctrl #(.clock_type("Global Clock"),.intended_device_family("Cyclone IV E")) receive_clock(
  .inclk({3'b0,source}),.clkselect(2'b0),.ena(1'b1),.outclk(receive));
`else
 assign receive=source;
`endif
endmodule
