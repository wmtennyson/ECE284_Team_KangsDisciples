module core #(
    parameter bw      = 4,
    parameter psum_bw = 16,
    parameter col     = 8,
    parameter row     = 8,
    parameter num     = 2048,
    parameter y_bw    = 32     // Part 2: ymem / SFU lane width
) (
    input  logic clk,
    input  logic reset,

    // Inputs
    input logic [48:0] inst,
    input logic [bw*row-1:0] D_xmem,

    // Outputs
    output logic ofifo_valid,
    output logic [col*psum_bw-1:0] sfp_out
);

    // Regs and Wires
    logic load;             // inst[0]
    logic execute;          // inst[1]
    logic l0_wr;            // inst[2]
    logic l0_rd;            // inst[3]
    logic sfu_wb;           // inst[4] - Repurposed from unused ififo_rd bit
    logic ofifo_rd;         // inst[6]

    logic [10:0] xmem_addr; // inst[17:7]
    logic xmem_wen;         // inst[18]
    logic xmem_cen;         // inst[19]

    logic [10:0] pmem_addr; // inst[30:20]
    logic pmem_wen;         // inst[31]
    logic pmem_cen;         // inst[32]

    logic acc;              // inst[33]

    // Part 2
    logic act_signed;       // inst[5]     - repurposed from unused ififo_wr bit
    logic shift4;           // inst[34]
    logic y_acc;            // inst[35]
    logic sfu_clr;          // inst[36]
    logic ymem_cen;         // inst[37]
    logic ymem_wen;         // inst[38]
    logic [9:0] ymem_addr;  // inst[48:39]
    logic [col*y_bw-1:0] ymem_d, ymem_q;

    logic [bw*row-1:0]       xmem_q;
    logic [col*psum_bw-1:0]  pmem_d;
    logic [col*psum_bw-1:0]  pmem_q;

    logic [col*psum_bw-1:0] ofifo_data;   // psum from ofifo

    // Assignments
    assign load      = inst[0];
    assign execute   = inst[1];
    assign l0_wr     = inst[2];
    assign l0_rd     = inst[3];
    assign sfu_wb    = inst[4];
    assign ofifo_rd  = inst[6];

    assign xmem_addr = inst[17:7];
    assign xmem_wen  = inst[18];
    assign xmem_cen  = inst[19];

    assign pmem_addr = inst[30:20];
    assign pmem_wen  = inst[31];
    assign pmem_cen  = inst[32];

    assign acc       = inst[33];

    assign act_signed = inst[5];
    assign shift4     = inst[34];
    assign y_acc      = inst[35];
    assign sfu_clr    = inst[36];
    assign ymem_cen   = inst[37];
    assign ymem_wen   = inst[38];
    assign ymem_addr  = inst[48:39];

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

    // Part 2: Y0 and the running / reconstructed Yi, frame*256 + o
    sram_w2048 #(
        .num    (1024),
        .width  (col*y_bw)
    ) ymem_inst(
        .CLK    (clk),
        .WEN    (ymem_wen),
        .CEN    (ymem_cen),
        .D      (ymem_d),
        .A      ({1'b0, ymem_addr}),
        .Q      (ymem_q)
    );

    // Corelet
    corelet #(
        .bw             (bw),
        .psum_bw        (psum_bw),
        .col            (col),
        .row            (row),
        .y_bw           (y_bw)
    ) corelet_inst (
        .clk            (clk),
        .reset          (reset),

        .load           (load),
        .execute        (execute),
        .l0_wr          (l0_wr),
        .l0_rd          (l0_rd),
        .ofifo_rd       (ofifo_rd),
        .acc            (acc),
        .act_signed     (act_signed),
        .shift4         (shift4),
        .y_acc          (y_acc),
        .sfu_clr        (sfu_clr),

        .l0_in          (xmem_q),
        .sfu_in         (pmem_q),
        .ofifo_out      (ofifo_data),
        .ofifo_valid    (ofifo_valid),
        .sfp_out        (sfp_out),
        .y_in           (ymem_q),
        .y_out          (ymem_d)
    );

    // SFU Writeback
    // 0: write ofifo psum to pmem, 1: sfu writeback to pmem
    assign pmem_d = sfu_wb ? sfp_out : ofifo_data;
endmodule
