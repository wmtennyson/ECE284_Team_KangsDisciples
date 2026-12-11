// Corelet is just core w/o srams
// Control bits are decoded from inst in core.v and passed in individually.
//
// alpha_ctrl: on-chip controller integrated here in corelet so Quartus synthesizes it
// with the rest of corelet. While the FSM is idle the exteral ("manual") control bits pass straight
// through (testbench preloads, old core_tb.v sequences); while it runs, it drives everything.
// The SRAMs stay outside (core.sv), so the SRAM control the controller generates leaves corelet as
// outputs. cfg_* and man_* inputs are meant to be Quartus virtual pins (static config / testbench-only
// manual mode), keeping the pin count inside the device (baseline already uses 425 / 508).
module corelet #(
    parameter bw      = 4,
    parameter psum_bw = 16,
    parameter col     = 8,
    parameter row     = 8,
    parameter SPARSE_NM = 0, // 0 is baseline, 1 is 2:4 pruned
    parameter CTRL_OPT  = 127 // ctrl.sv cycle-saving options (bit mask); 127 = all C1-C7 (synthesis)
) (
    input  logic clk,
    input  logic reset,

    // Control (manual mode, used while the controller is idle)
    input  logic load,       // inst[0]
    input  logic execute,    // inst[1]
    input  logic l0_wr,      // inst[2]
    input  logic l0_rd,      // inst[3]
    input  logic ofifo_rd,   // inst[6]
    input  logic acc,        // inst[33]
    input  logic        man_sfu_wb,    // inst[4]
    input  logic [10:0] man_xmem_a,    // inst[17:7]
    input  logic        man_xmem_wen,  // inst[18]
    input  logic        man_xmem_cen,  // inst[19]
    input  logic [10:0] man_pmem_a,    // inst[30:20]
    input  logic        man_pmem_wen,  // inst[31]
    input  logic        man_pmem_cen,  // inst[32]

    // Controller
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
    output logic        busy,
    output logic        done,

    // SRAM control (manual or controller, after the mux) -> core.sv SRAMs
    output logic        sfu_wb,
    output logic [10:0] xmem_a,
    output logic        xmem_wen,
    output logic        xmem_cen,
    output logic [10:0] pmem_a,
    output logic        pmem_wen,
    output logic        pmem_cen,

    // Data
    input  logic [row*bw-1:0]      l0_in,      // xmem read data
    input  logic [col*psum_bw-1:0] sfu_in,     // pmem read data
    output logic [col*psum_bw-1:0] ofifo_out,  // -> pmem write data
    output logic                   ofifo_valid,
    output logic [col*psum_bw-1:0] sfp_out
    );

    // ---------------- controller + manual/FSM mux----------------
    logic [33:0] ctrl_inst;
    logic        ctrl_inst_valid;
    logic        ctrl_rst;      // per-kij array reset and SFU clear
    logic        ctrl_arr_clr;  // C7 array-only clear
    logic        arr_clr;       // (was the arr_clr input port)
    logic        rst_i;         // reset seen by L0 / array / OFIFO / SFU (was core's reset | ctrl_rst)
    logic [33:0] man_inst;      // manual control reassembled in the inst encoding (bit 5 unused)
    logic [33:0] inst_m;        // muxed inst; also read by test/core_trace_mon.v

    ctrl #(.col(col), .row(row), .OPT(CTRL_OPT)) ctrl_inst_u (
    .clk           (clk),
    .reset         (reset),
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
    .busy          (busy),
    .done          (done),
    .inst_valid    (ctrl_inst_valid),
    .inst          (ctrl_inst),
    .core_rst      (ctrl_rst),
    .arr_clr       (ctrl_arr_clr)
    );

    assign man_inst = {acc, man_pmem_cen, man_pmem_wen, man_pmem_a, man_xmem_cen, man_xmem_wen,
                     man_xmem_a, ofifo_rd, 1'b0, man_sfu_wb, l0_rd, l0_wr, execute, load};
    assign inst_m   = ctrl_inst_valid ? ctrl_inst : man_inst;
    assign rst_i    = reset | ctrl_rst;
    assign arr_clr  = ctrl_arr_clr;

    assign sfu_wb   = inst_m[4];
    assign xmem_a   = inst_m[17:7];
    assign xmem_wen = inst_m[18];
    assign xmem_cen = inst_m[19];
    assign pmem_a   = inst_m[30:20];
    assign pmem_wen = inst_m[31];
    assign pmem_cen = inst_m[32];

    // compute control after the mux
    logic load_m, execute_m, l0_wr_m, l0_rd_m, ofifo_rd_m, acc_m;
    assign load_m     = inst_m[0];
    assign execute_m  = inst_m[1];
    assign l0_wr_m    = inst_m[2];
    assign l0_rd_m    = inst_m[3];
    assign ofifo_rd_m = inst_m[6];
    assign acc_m      = inst_m[33];

    // Dense vs 2:4 sizes. 2:4: groups of 4 input channels, 2 kept weights (= 2 array rows) per group.
    localparam arr_row = SPARSE_NM ? row/2 : row;  // array rows
    localparam abw     = SPARSE_NM ? 4*bw  : bw;   // west->east bus per row (2:4: one group's 4 activations)
    localparam l0_row  = SPARSE_NM ? row/4 : row;  // L0 FIFOs (2:4: one per group)
    localparam l0_skew = SPARSE_NM ? 2     : 1;    // cycles between FIFOs (= array rows per FIFO)

    // Internal wires
    logic [l0_row*abw-1:0] l0_out;
    logic [arr_row*abw-1:0] array_in;  // L0 -> array west inputs
    logic [col*psum_bw-1:0] array_out;
    logic [col-1:0] array_valid; 

    // Allow reads and instructions already in the pipelines to finish after issue stops.
    localparam L0_DRAIN = (l0_row - 1) * l0_skew + 1;
    localparam ARRAY_DRAIN = arr_row + col + 2;
    logic [$clog2(L0_DRAIN + 1)-1:0] l0_cnt;
    logic [$clog2(ARRAY_DRAIN + 1)-1:0] array_cnt;
    logic ofifo_rd_q;

    always_ff @(posedge clk) begin
    if (rst_i)
        l0_cnt <= '0;
    else if (l0_rd_m)
        l0_cnt <= L0_DRAIN;
    else if (l0_cnt != 0)
        l0_cnt <= l0_cnt - 1'b1;

    // Row instruction delays keep shifting during reset and array-only clear.
    if (rst_i || arr_clr || load_m || execute_m)
        array_cnt <= ARRAY_DRAIN;
    else if (array_cnt != 0)
        array_cnt <= array_cnt - 1'b1;

        ofifo_rd_q <= !rst_i && ofifo_rd_m;
    end

    logic en_l0_l, en_array_l, en_ofifo_l, en_sfu_l;
    // Hold each enable stable throughout the clock's high phase.
    always_latch begin
        if (!clk) begin
            en_l0_l    <= rst_i || l0_wr_m || l0_rd_m || (l0_cnt != 0);
            en_array_l <= rst_i || arr_clr || load_m || execute_m || (array_cnt != 0);
            en_ofifo_l <= rst_i || (|array_valid) || ofifo_rd_m || ofifo_rd_q;
            en_sfu_l   <= rst_i || acc_m;
        end
    end

    wire gclk_l0    = clk & en_l0_l;
    wire gclk_array = clk & en_array_l;
    wire gclk_ofifo = clk & en_ofifo_l;
    wire gclk_sfu   = clk & en_sfu_l;

    l0 #(.row(l0_row), .bw(abw), .skew(l0_skew)) 
    l0_inst (
    .clk     (gclk_l0),
    .reset   (rst_i),
    .in      (l0_in),
    .out     (l0_out),
    .rd      (l0_rd_m),
    .wr      (l0_wr_m), 
    .o_full  (),
    .o_ready ()
    );

    // L0 -> array. Dense: one FIFO per row. 2:4: group g's FIFO feeds row 2g directly and
    // row 2g+1 through a 1-cycle register, matching the array's 1-cycle-per-row instruction delay.
    genvar g;   // Quartus 19.1: genvar declared outside the loop (as on main)
    generate
        if (SPARSE_NM) begin : gen_sparse_in
            for (g = 0; g < l0_row; g = g + 1) begin : grp
                logic [abw-1:0] dly_q;
                always_ff @(posedge clk) begin
                    if (rst_i | arr_clr) dly_q <= '0; 
                    else dly_q <= l0_out[g*abw +: abw];
                    end
                    assign array_in[(2*g)  *abw +: abw] = l0_out[g*abw +: abw];  // even row: FIFO g
                    assign array_in[(2*g+1)*abw +: abw] = dly_q; // odd row: FIFO g, 1 cycle later
                end
            end else begin : gen_dense_in
            assign array_in = l0_out;
        end
    endgenerate


    mac_array #(.bw(bw), .psum_bw(psum_bw), .col(col), .row(arr_row), .abw(abw), .SPARSE_NM(SPARSE_NM)) 
    mac_array_inst (
    .clk    (gclk_array),
    .reset  (rst_i | arr_clr), 
    .in_w   (array_in),
    .in_n   ('0),
    .inst_w ({execute_m, load_m}), 
    .out_s  (array_out),
    .valid  (array_valid)
    );

    ofifo #(.col(col), .bw(psum_bw)) 
    ofifo_inst (
    .clk     (gclk_ofifo),
    .reset   (rst_i), 
    .in      (array_out),
    .out     (ofifo_out),
    .rd      (ofifo_rd_m),
    .wr      (array_valid),
    .o_full  (),
    .o_ready (),
    .o_valid (ofifo_valid)
    );

    sfu #(.col(col), .psum_bw(psum_bw)) 
    sfu_inst (
    .clk   (gclk_sfu),
    .reset (rst_i), 
    .acc   (acc_m), 
    .in    (sfu_in),
    .out   (sfp_out)
    );

endmodule

