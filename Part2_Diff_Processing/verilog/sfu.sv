// SFU performing accumulate + ReLU
//
// Sits between the pmem read port and the core output (sfp_out).
// Each cycle `acc` is high, take pmem read data and split across columns
// add each slice into its columns accumulator
// ReLU each accumulator and pack result
//
// Part 2: 32-bit accumulators (Y reaches ~34k). shift4 adds the psum << 4 (X0_high pass),
// y_acc adds a 32-bit ymem word (running total / Y0), clr zeroes without the global reset
// (which would re-arm the PE weights). y_out is the raw sum (no ReLU) for ymem.

module sfu #(
  parameter col = 8,
  parameter psum_bw = 16,
  parameter y_bw = 32
) (
  input logic clk,
  input logic reset,
  input logic acc,  // accumulate enable from inst[33] in tb
  input logic shift4,  // with acc: add psum << 4
  input logic y_acc,   // add y_in (may be set together with acc)
  input logic clr,     // zero the accumulators
  input logic [col*psum_bw-1:0] in, // pmem read data
  input logic [col*y_bw-1:0] y_in,  // ymem read data
  output logic [col*psum_bw-1:0] out,
  output logic [col*y_bw-1:0] y_out
);


  // signed accumulators for each column
  logic signed [y_bw-1:0] acc_reg [col];

  always @(posedge clk) begin
    if (reset || clr) begin
      for (int i = 0; i < col; i++)
        acc_reg[i] <= '0;
    end else if (acc || y_acc) begin
        for (int i = 0; i < col; i++) begin
            acc_reg[i] <= acc_reg[i]
                        + (acc   ? (shift4 ? y_bw'($signed(in[i*psum_bw +: psum_bw])) <<< 4
                                           : y_bw'($signed(in[i*psum_bw +: psum_bw]))) : '0)
                        + (y_acc ? $signed(y_in[i*y_bw +: y_bw]) : '0);
        end
    end
  end


  // ReLU each column and pack into out
  always @(*) begin
    for (int i = 0; i < col; i++) begin
      if (acc_reg[i] < 0)
        out[i*psum_bw +: psum_bw] = '0;
      else
        out[i*psum_bw +: psum_bw] = acc_reg[i][psum_bw-1:0];
      y_out[i*y_bw +: y_bw] = acc_reg[i];
    end
  end


endmodule
