// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
// Three 1024-byte scan lines, exactly three M9K blocks. Mixed 32-bit service
// writes / synchronous 8-bit pixel reads; prefetch spans two future lines.
module pc1640_output_line_ram(
 input wire write_clk,write,input wire [9:0] write_address,input wire [31:0] write_data,
 input wire read_clk,read_enable,input wire [11:0] read_address,output wire [7:0] read_data
);
 wire [7:0] q[0:2];reg [1:0] read_bank;
 always @(posedge read_clk)if(read_enable)read_bank<=read_address[11:10];
 assign read_data=read_bank<3 ? q[read_bank]:8'b0;
 genvar i;
 generate for(i=0;i<3;i=i+1)begin:bank
`ifdef SYNTHESIS
 altsyncram #(
  .operation_mode("DUAL_PORT"),.intended_device_family("Cyclone IV E"),
  .width_a(32),.widthad_a(8),.numwords_a(256),.width_byteena_a(1),
  .width_b(8),.widthad_b(10),.numwords_b(1024),.width_byteena_b(1),
  .address_reg_b("CLOCK1"),.outdata_reg_b("UNREGISTERED"),
  .clock_enable_input_b("NORMAL"),
  .read_during_write_mode_mixed_ports("DONT_CARE"),.ram_block_type("M9K"),
  .lpm_type("altsyncram"),.power_up_uninitialized("TRUE")
 ) ram(.clock0(write_clk),.clock1(read_clk),.clocken0(1'b1),.clocken1(read_enable),
  .address_a(write_address[7:0]),.data_a(write_data),.wren_a(write && write_address[9:8]==2'(i)),.byteena_a(1'b1),
  .address_b(read_address[9:0]),.rden_b(1'b1),.wren_b(1'b0),.data_b(8'b0),.byteena_b(1'b1),
  .q_b(q[i]),.aclr0(1'b0),.aclr1(1'b0),.addressstall_a(1'b0),.addressstall_b(1'b0));
`else
 reg [7:0] memory[0:1023];reg [7:0] pixel;
 always @(posedge write_clk)if(write && write_address[9:8]==2'(i))for(integer b=0;b<4;b=b+1)memory[{write_address[7:0],2'b0}+10'(b)]<=write_data[b*8 +:8];
 always @(posedge read_clk)if(read_enable)pixel<=memory[read_address[9:0]];
 assign q[i]=pixel;
`endif
 end endgenerate
endmodule
