// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// The 8087 menu option of the MiSTer build. A change of the selection
// requests a restart of the PC (one clock of restart); the socket takes the
// selection while the CPU is in reset, so it is filled or emptied by that
// restart.
module pc1640_ndp_option(
 input wire clk,cold_reset,cpu_reset,selected,
 output reg fitted,restart
);
 reg seen;
 always @(posedge clk)begin
  if(cold_reset)begin seen<=0;restart<=0;fitted<=0;end
  else begin
   seen<=selected;restart<=selected!=seen;
   if(cpu_reset)fitted<=selected;
  end
 end
endmodule
