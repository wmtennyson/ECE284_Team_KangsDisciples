module core #(
    parameter bw      = 4,
    parameter psum_bw = 16,
    parameter col     = 8,
    parameter row     = 8,
    parameter num     = 2048,
    parameter SPARSE_NM = 0,
    parameter CTRL_OPT  = 0  
) (
    input  logic clk,
    input  logic reset,

    // Inputs
    input logic [33:0] inst,  
    input logic [bw*row-1:0] D_xmem,

    // Controller, all default to 0 so old testbenches still work
    input  logic        start         = 1'b0,
    input  logic [1:0]  cfg_k         = '0,
    input  logic [6:0]  cfg_h         = '0,
    input  logic [6:0]  cfg_w         = '0,
    input  logic [3:0]  cfg_n_it      = '0,
    input  logic [3:0]  cfg_n_ot      = '0,
    input  logic [10:0] cfg_x_base    = '0,
    input  logic [10:0] cfg_w_base    = '0,
    input  logic [10:0] cfg_psum_base = '0,
    input  logic [10:0] cfg_out_base  = '0,
    input  logic        cfg_act_signed = 1'b0, // alpha_nlp
    input  logic        cfg_no_relu    = 1'b0, // alpha_nlp
    output logic        busy,
    output logic        done,

    // Outputs
    output logic ofifo_valid,
    output logic [col*psum_bw-1:0] sfp_out
);

    // Regs and Wires
    logic load;             // inst[0]
    logic execute;          // inst[1]
    logic l0_wr;            // inst[2]
    logic l0_rd;            // inst[3]
    logic sfu_wb;           // inst[4] 
    logic man_sfu_wb;       // manual inst[4]
    logic ofifo_rd;         // inst[6]

    logic [10:0] xmem_addr; // inst[17:7]
    logic xmem_wen;         // inst[18]
    logic xmem_cen;         // inst[19]

    logic [10:0] pmem_addr; // inst[30:20]
    logic pmem_wen;         // inst[31]
    logic pmem_cen;         // inst[32]
    // Task A: the xmem_* / pmem_* above now come from corelet (manual or controller, after the mux);
    // the decoded manual bits go to corelet as man_*
    logic [10:0] man_xmem_addr, man_pmem_addr;
    logic man_xmem_wen, man_xmem_cen, man_pmem_wen, man_pmem_cen;

    logic acc;              // inst[33]

    logic [bw*row-1:0]       xmem_q;
    logic [col*psum_bw-1:0]  pmem_d;
    logic [col*psum_bw-1:0]  pmem_q;

    logic [col*psum_bw-1:0] ofifo_data;   // psum from ofifo

    // Assignments
    assign load      = inst[0];
    assign execute   = inst[1];
    assign l0_wr     = inst[2];
    assign l0_rd     = inst[3];
    assign man_sfu_wb = inst[4];
    assign ofifo_rd  = inst[6];

    assign man_xmem_addr = inst[17:7];
    assign man_xmem_wen  = inst[18];
    assign man_xmem_cen  = inst[19];

    assign man_pmem_addr = inst[30:20];
    assign man_pmem_wen  = inst[31];
    assign man_pmem_cen  = inst[32];

    assign acc       = inst[33];

    // SRAM
    sram_w2048 #(
        .num    (num),
        .width  (row*bw)
    ) xmem_inst(
        .CLK    (clk),
        .WEN    (xmem_wen),
        .CEN    (xmem_cen),
        .D      (D_xmem),
        .A      (xmem_addr),
        .Q      (xmem_q)
    );

    sram_w2048 #(
        .num    (num),
        .width  (col*psum_bw)
    ) pmem_inst(
        .CLK    (clk),
        .WEN    (pmem_wen),
        .CEN    (pmem_cen),
        .D      (pmem_d),
        .A      (pmem_addr),
        .Q      (pmem_q)
    );

    // Corelet
    corelet #(
        .bw             (bw),
        .psum_bw        (psum_bw),
        .col            (col),
        .row            (row),
        .SPARSE_NM      (SPARSE_NM),
        .CTRL_OPT       (CTRL_OPT)   
    ) corelet_inst (
        .clk            (clk),
        .reset          (reset),

        .load           (load),
        .execute        (execute),
        .l0_wr          (l0_wr),
        .l0_rd          (l0_rd),
        .ofifo_rd       (ofifo_rd),
        .acc            (acc),

        // manual SRAM control in, muxed SRAM control out
        .man_sfu_wb     (man_sfu_wb),
        .man_xmem_a     (man_xmem_addr),
        .man_xmem_wen   (man_xmem_wen),
        .man_xmem_cen   (man_xmem_cen),
        .man_pmem_a     (man_pmem_addr),
        .man_pmem_wen   (man_pmem_wen),
        .man_pmem_cen   (man_pmem_cen),
        .sfu_wb         (sfu_wb),
        .xmem_a         (xmem_addr),
        .xmem_wen       (xmem_wen),
        .xmem_cen       (xmem_cen),
        .pmem_a         (pmem_addr),
        .pmem_wen       (pmem_wen),
        .pmem_cen       (pmem_cen),

        .start          (start),
        .cfg_k          (cfg_k),
        .cfg_h          (cfg_h),
        .cfg_w          (cfg_w),
        .cfg_n_it       (cfg_n_it),
        .cfg_n_ot       (cfg_n_ot),
        .cfg_x_base     (cfg_x_base),
        .cfg_w_base     (cfg_w_base),
        .cfg_psum_base  (cfg_psum_base),
        .cfg_out_base   (cfg_out_base),
        .cfg_act_signed (cfg_act_signed),
        .cfg_no_relu    (cfg_no_relu),
        .busy           (busy),
        .done           (done),

        .l0_in          (xmem_q),
        .sfu_in         (pmem_q),
        .ofifo_out      (ofifo_data),
        .ofifo_valid    (ofifo_valid),
        .sfp_out        (sfp_out)
    );

    // SFU Writeback
    // 0: write ofifo psum to pmem, 1: sfu writeback to pmem
    assign pmem_d = sfu_wb ? sfp_out : ofifo_data;
endmodule
