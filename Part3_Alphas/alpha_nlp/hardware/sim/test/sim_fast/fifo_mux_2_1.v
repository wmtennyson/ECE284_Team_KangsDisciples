// SIMULATION-ONLY behavioral stand-in for verilog/fifo_mux_2_1.v (alpha_ctrl).
module fifo_mux_2_1(in0, in1, sel, out);
  parameter bw = 8;
  input  [bw-1:0] in0;
  input  [bw-1:0] in1;
  input           sel;
  output [bw-1:0] out;
  assign out = sel ? in1 : in0;
endmodule
