// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// What the selected monitor shows for the six colour wires of an EGA mode.
// ECD in 200-line IRGB mode takes common intensity from the green secondary.
// The PC-MD has one video wire, pin 7 (secondary blue), and one intensity
// wire, pin 6 (secondary green); it does not use the primaries. Intensity
// without video is not described: it gets the lowest grey level.
module pc1640_monitor_colour(
 input wire irgb,mono,
 input wire [5:0] red_in,green_in,blue_in,
 output wire [5:0] red,green,blue
);
 wire intense=green_in[4];
 wire brown=red_in[5] && green_in[5] && !blue_in[5] && !intense;
 wire [5:0] grey={3{blue_in[4],intense}};
 assign red=mono ? grey:irgb ? {3{red_in[5],intense}}:red_in;
 assign green=mono ? grey:irgb ? (brown ? 6'd21:{3{green_in[5],intense}}):green_in;
 assign blue=mono ? grey:irgb ? {3{blue_in[5],intense}}:blue_in;
endmodule
