// core + on-chip controller (alpha_ctrl, stages 2-3).
//
// Wraps the unchanged core (corelet + xmem + pmem) and drives its inst / reset from ctrl.sv
// while a layer runs. While the controller is idle the external inst passes straight
// through, so the testbench preloads the SRAMs (and old-style manual sequences still work)
// exactly as before. core's reset = external reset OR the controller's per-kij reset.
module core_ctrl #(
  parameter bw        = 4,
  parameter psum_bw   = 16,
  parameter col       = 8,
  parameter row       = 8,
  parameter num       = 2048,
  parameter SPARSE_NM = 0,
  parameter CTRL_OPT  = 0  // ctrl.sv cycle-saving options (bit mask, see ctrl.sv); 0 = baseline sequence
) (
  input  logic clk,
  input  logic reset,

  // manual interface (same as core)
  input  logic [33:0]           inst,
  input  logic [bw*row-1:0]     D_xmem,
  output logic                  ofifo_valid,
  output logic [col*psum_bw-1:0] sfp_out,

  // controller
  input  logic        start,
  input  logic [1:0]  cfg_k,
  input  logic [6:0]  cfg_h,
  input  logic [6:0]  cfg_w,
  input  logic [3:0]  cfg_n_it,
  input  logic [3:0]  cfg_n_ot,
  input  logic [10:0] cfg_x_base,
  input  logic [10:0] cfg_w_base,
  input  logic [10:0] cfg_psum_base,
  input  logic [10:0] cfg_out_base,
  input  logic        cfg_act_signed = 1'b0, // alpha_nlp
  input  logic        cfg_no_relu    = 1'b0, // alpha_nlp
  output logic        busy,
  output logic        done
);

  core #(
    .bw        (bw),
    .psum_bw   (psum_bw),
    .col       (col),
    .row       (row),
    .num       (num),
    .SPARSE_NM (SPARSE_NM),
    .CTRL_OPT  (CTRL_OPT)
  ) core_instance (
    .clk           (clk),
    .reset         (reset),
    .inst          (inst),
    .D_xmem        (D_xmem),
    .start         (start),
    .cfg_k         (cfg_k),
    .cfg_h         (cfg_h),
    .cfg_w         (cfg_w),
    .cfg_n_it      (cfg_n_it),
    .cfg_n_ot      (cfg_n_ot),
    .cfg_x_base    (cfg_x_base),
    .cfg_w_base    (cfg_w_base),
    .cfg_psum_base (cfg_psum_base),
    .cfg_out_base  (cfg_out_base),
    .cfg_act_signed (cfg_act_signed),
    .cfg_no_relu   (cfg_no_relu),
    .busy          (busy),
    .done          (done),
    .ofifo_valid   (ofifo_valid),
    .sfp_out       (sfp_out)
  );


endmodule
