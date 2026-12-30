// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// The MiSTer audio sum: the main board's sound (speaker and drive sounds,
// board_sample), the FM at half scale, the gain of pc1640_audio_mix, and
// the Sound Blaster DAC at half scale, the level of the FM, so a full-scale
// 8-bit sample is +-16384. Only the final signed sum saturates to 16 bits.
module pc1640_mister_audio_mix(
 input wire fm_enable,
 input wire signed [15:0] board_sample,fm_sample,sb_sample,
 output wire signed [15:0] mixed
);
 wire signed [17:0] board_wide={{2{board_sample[15]}},board_sample};
 wire signed [17:0] fm_wide={{2{fm_sample[15]}},fm_sample};
 wire signed [17:0] sb_wide={{2{sb_sample[15]}},sb_sample};
 wire signed [17:0] fm_level=fm_enable ? (fm_wide>>>1):18'sd0;
 wire signed [17:0] sb_level=sb_wide>>>1;
 wire signed [17:0] sum=board_wide+fm_level+sb_level;
 // The sum is out of the signed 16-bit range when its three top bits differ.
 wire in_range=sum[17:15]==3'b000 || sum[17:15]==3'b111;
 assign mixed=in_range ? sum[15:0]:{sum[17],{15{!sum[17]}}};
endmodule
