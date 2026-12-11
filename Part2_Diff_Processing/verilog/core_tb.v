// Created by prof. Mingu Kang @VVIP Lab in UCSD ECE department
// Please do not spread this code without permission
// Part 2: differential video-frame processing. Per kij, W is loaded once and kept in the PEs
// for 5 passes (X0_high, X0_low, dX1, dX2, dX3). The SFU folds each kij into YMEM
// (Y0 += 16*high + low, dYi += dXi), then reconstructs Yi = Y0 + dYi.
`timescale 1ns/1ps

module core_tb;

// Parameters
parameter bw = 4;
parameter psum_bw = 16;
parameter y_bw = 32;
parameter len_kij = 9;
parameter len_onij = 256;   // 16x16 output
parameter col = 8;
parameter row = 8;
parameter len_nij = 324;    // 18x18 padded input
parameter in_width = 18;    // padded input width
parameter out_width = 16;   // output width
parameter n_pass = 5;       // X0_high, X0_low, dX1, dX2, dX3
parameter n_frame = 4;      // Y0..Y3
parameter chunk = 54;       // pixels per L0 / OFIFO round (both are 64 deep)
parameter w_base = 1792;    // weights in XMEM, after the 5 x 324 activations

reg clk = 0;
reg reset = 1;

wire [48:0] inst_q;

reg [1:0]  inst_w_q = 0;
reg [bw*row-1:0] D_xmem_q = 0;
reg CEN_xmem = 1;
reg WEN_xmem = 1;
reg [10:0] A_xmem = 0;
reg CEN_xmem_q = 1;
reg WEN_xmem_q = 1;
reg [10:0] A_xmem_q = 0;
reg CEN_pmem = 1;
reg WEN_pmem = 1;
reg [10:0] A_pmem = 0;
reg CEN_pmem_q = 1;
reg WEN_pmem_q = 1;
reg [10:0] A_pmem_q = 0;
reg ofifo_rd_q = 0;
reg l0_rd_q = 0;
reg l0_wr_q = 0;
reg execute_q = 0;
reg load_q = 0;
reg acc_q = 0;
reg acc = 0;

reg [1:0]  inst_w;
reg [bw*row-1:0] D_xmem;
reg [y_bw*col-1:0] answer;


reg ofifo_rd;
reg l0_rd;
reg l0_wr;
reg execute;
reg load;
reg [8*30:1] stringvar;
reg [8*30:1] w_file_name;
reg [8*30:1] x_file_name;
wire ofifo_valid;
wire [col*psum_bw-1:0] sfp_out;

integer x_file, x_scan_file ; // file_handler
integer w_file, w_scan_file ; // file_handler
integer out_file, out_scan_file ; // file_handler
integer captured_data;
integer t, i, j, k, kij;
integer error, frame_error;

// === Added definitions ===
// 2D kij and onij mappings
integer ky, kx, oy, ox;

// SFU writeback signal
reg sfu_wb_q = 0;
reg sfu_wb;

// === Part 2 definitions ===
// Activation mode, SFU controls and YMEM (Y0 / dYi / Yi, frame*256 + o)
reg act_signed = 0, act_signed_q = 0;
reg shift4 = 0, shift4_q = 0;
reg y_acc = 0, y_acc_q = 0;
reg sfu_clr = 0, sfu_clr_q = 0;
reg CEN_ymem = 1;
reg WEN_ymem = 1;
reg [9:0] A_ymem = 0;
reg CEN_ymem_q = 1;
reg WEN_ymem_q = 1;
reg [9:0] A_ymem_q = 0;

// Loop indices: pass, chunk, frame, output pixel, padded input pixel
integer p, c, f, o, nij, base;

// Pass / cycle counts
integer cycle = 0, t0, passes = 0, pass_cycles = 0, sfu_cycles = 0;


// Map signals to instructions
assign inst_q[48:39] = A_ymem_q;
assign inst_q[38] = WEN_ymem_q;
assign inst_q[37] = CEN_ymem_q;
assign inst_q[36] = sfu_clr_q;
assign inst_q[35] = y_acc_q;
assign inst_q[34] = shift4_q;
assign inst_q[33] = acc_q;
assign inst_q[32] = CEN_pmem_q;
assign inst_q[31] = WEN_pmem_q;
assign inst_q[30:20] = A_pmem_q;
assign inst_q[19]   = CEN_xmem_q;
assign inst_q[18]   = WEN_xmem_q;
assign inst_q[17:7] = A_xmem_q;
assign inst_q[6]   = ofifo_rd_q;
assign inst_q[5]   = act_signed_q;
assign inst_q[4]   = sfu_wb_q;
assign inst_q[3]   = l0_rd_q;
assign inst_q[2]   = l0_wr_q;
assign inst_q[1]   = execute_q;
assign inst_q[0]   = load_q;


core  #(.bw(bw), .col(col), .row(row), .y_bw(y_bw)) core_instance (
	.clk(clk),
	.inst(inst_q),
	.ofifo_valid(ofifo_valid),
        .D_xmem(D_xmem_q),
        .sfp_out(sfp_out),
	.reset(reset));


initial begin

  inst_w   = 0;
  D_xmem   = 0;
  CEN_xmem = 1;
  WEN_xmem = 1;
  A_xmem   = 0;
  ofifo_rd = 0;
  sfu_wb   = 0;  // Added for sfu writeback
  l0_rd    = 0;
  l0_wr    = 0;
  execute  = 0;
  load     = 0;

  // A VCD of the whole run is several hundred MB; uncomment to debug
  // $dumpfile("core_tb.vcd");
  // $dumpvars(0,core_tb);

  //////// Reset /////////
  #0.5 clk = 1'b0;   reset = 1;
  #0.5 clk = 1'b1;

  for (i=0; i<10 ; i=i+1) begin
    #0.5 clk = 1'b0;
    #0.5 clk = 1'b1;
  end

  #0.5 clk = 1'b0;   reset = 0;
  #0.5 clk = 1'b1;

  #0.5 clk = 1'b0;
  #0.5 clk = 1'b1;
  /////////////////////////

  /////// Activation data writing to memory ///////
  // XMEM[p*324 + nij]: p = 0 X0_high, 1 X0_low, 2..4 dX1..dX3 (dX computed by the host, gen_diff.py)
  for (p=0; p<n_pass; p=p+1) begin
    case (p)
      0: x_file_name = "x0_high.txt";
      1: x_file_name = "x0_low.txt";
      2: x_file_name = "dx1.txt";
      3: x_file_name = "dx2.txt";
      4: x_file_name = "dx3.txt";
    endcase
    x_file = $fopen(x_file_name, "r");
    if (x_file == 0) $fatal(1, "CANT READ %0s", x_file_name);
    // Following three lines are to remove the first three comment lines of the file
    x_scan_file = $fscanf(x_file,"%s", captured_data);
    x_scan_file = $fscanf(x_file,"%s", captured_data);
    x_scan_file = $fscanf(x_file,"%s", captured_data);

    for (t=0; t<len_nij; t=t+1) begin
      #0.5 clk = 1'b0;

      // Read line (all ic for current pixel)
      x_scan_file = $fscanf(x_file,"%32b", D_xmem);

      WEN_xmem = 0; CEN_xmem = 0;
      A_xmem = p*len_nij + t;

      #0.5 clk = 1'b1;
    end

    $fclose(x_file);
  end

  #0.5 clk = 1'b0;  WEN_xmem = 1;  CEN_xmem = 1; A_xmem = 0;
  #0.5 clk = 1'b1;
  /////////////////////////////////////////////////


  for (kij=0; kij<len_kij; kij=kij+1) begin  // kij loop

    // Get 2D location of current kij
    ky = kij / 3;
    kx = kij % 3;

    #0.5 clk = 1'b0;   reset = 1;
    #0.5 clk = 1'b1;

    for (i=0; i<10 ; i=i+1) begin
      #0.5 clk = 1'b0;
      #0.5 clk = 1'b1;
    end

    #0.5 clk = 1'b0;   reset = 0;
    #0.5 clk = 1'b1;

    #0.5 clk = 1'b0;
    #0.5 clk = 1'b1;


    /////// Kernel data writing to memory ///////

    // One weight file per kij
    $sformat(w_file_name, "weight_kij%0d.txt", kij);
    w_file = $fopen(w_file_name, "r");
    if (w_file == 0) $fatal(1, "CANT READ %0s", w_file_name);
    w_scan_file = $fscanf(w_file,"%s", captured_data);
    w_scan_file = $fscanf(w_file,"%s", captured_data);
    w_scan_file = $fscanf(w_file,"%s", captured_data);

    A_xmem = w_base; // Start writing weights at address w_base

    for (t=0; t<col; t=t+1) begin
      #0.5 clk = 1'b0;

      // Read line (all ic for current kernel position)
      w_scan_file = $fscanf(w_file,"%32b", D_xmem);

      WEN_xmem = 0; CEN_xmem = 0;
      if (t>0) A_xmem = A_xmem + 1;

      #0.5 clk = 1'b1;
    end

    #0.5 clk = 1'b0;  WEN_xmem = 1;  CEN_xmem = 1; A_xmem = 0;
    #0.5 clk = 1'b1;

    $fclose(w_file);
    /////////////////////////////////////



    /////// Kernel data writing to L0 (Account for 1 cycle XMEM read latency) ///////

    // Prime XMEM read (xmem_q = XMEM[w_base] for first L0 write)
    #0.5 clk = 0;
    CEN_xmem = 0;
    WEN_xmem = 1;
    A_xmem = w_base;
    l0_wr = 0;
    #0.5 clk = 1;

    for (t=0; t<col; t=t+1) begin
      #0.5 clk = 1'b0;

      CEN_xmem = 0; WEN_xmem = 1;

      // Account for XMEM read latency and clamp last weight address (XMEM[w_base+7]).
      A_xmem = w_base + ((t< col-1) ? t+1 : col-1);
      l0_wr = 1;

      #0.5 clk = 1'b1;
    end

    // End weight transfer: stop L0 writes, deselect XMEM
    #0.5 clk = 1'b0; CEN_xmem = 1; l0_wr = 0;
    #0.5 clk = 1'b1;
    /////////////////////////////////////



    /////// Kernel loading to PEs ///////
    for (t=0; t<col; t=t+1) begin
      #0.5 clk = 1'b0; l0_rd = 1; load = 1;
      #0.5 clk = 1'b1;
    end
    /////////////////////////////////////



    ////// provide some intermission to clear up the kernel loading ///
    #0.5 clk = 1'b0;  load = 0; l0_rd = 0;
    #0.5 clk = 1'b1;


    for (i=0; i<10 ; i=i+1) begin
      #0.5 clk = 1'b0;
      #0.5 clk = 1'b1;
    end

    /////////////////////////////////////


    /////// 5 passes with the same W in the PEs (no reset, no reload) ///////
    // Pass p reads XMEM[p*324 + nij] and writes PMEM[p*324 + nij], in chunks of 54 pixels.
    for (p=0; p<n_pass; p=p+1) begin
      act_signed = (p >= 2);   // X0 nibbles unsigned, dX signed
      passes = passes + 1;
      t0 = cycle;

      for (c=0; c<len_nij/chunk; c=c+1) begin
        base = p*len_nij + c*chunk;

        /////// Activation data writing to L0 (Account for 1 cycle XMEM read latency) ///////
        // Prime XMEM read (xmem_q = XMEM[base] for first L0 write)
        #0.5 clk = 0;
        CEN_xmem = 0;
        WEN_xmem = 1;
        A_xmem = base;
        l0_wr = 0;
        #0.5 clk = 1;

        for (t=0; t<chunk; t=t+1) begin

          #0.5 clk = 1'b0;
          CEN_xmem = 0; WEN_xmem = 1;

          // Account for XMEM read latency and clamp last activation address of the chunk.
          A_xmem = base + ((t < chunk-1) ? t+1 : chunk-1);
          l0_wr = 1;

          #0.5 clk = 1'b1;
        end

        #0.5 clk = 1'b0;
        CEN_xmem = 1; l0_wr = 0;
        #0.5 clk = 1'b1;
        /////////////////////////////////////


        /////// Execution ///////
        // Execute one spatial position per cycle.
        for (t=0; t<chunk; t=t+1) begin
          #0.5 clk = 1'b0;
          execute = 1; l0_rd = 1;
          #0.5 clk = 1'b1;
        end

        #0.5 clk = 1'b0;
        execute = 0; l0_rd = 0;
        #0.5 clk = 1'b1;

        // Allow pipelined outputs to reach OFIFO.
        for (t=0; t<row+col+4; t=t+1) begin
          #0.5 clk = 1'b0;
          #0.5 clk = 1'b1;
        end
        /////////////////////////////////////


        //////// OFIFO READ ////////
        // PMEM stores one 128-bit psum per (pass, padded spatial position) for this kij.

        // Prime OFIFO read (prepare first psum of the chunk for first PMEM write)
        #0.5 clk = 1'b0;
        ofifo_rd = 1;
        CEN_pmem = 1;
        WEN_pmem = 1;
        #0.5 clk = 1'b1;

        for (t=0; t<chunk; t=t+1) begin
            #0.5 clk = 1'b0;

            // Account for OFIFO read latency and disable read on last iteration
            ofifo_rd = (t < chunk-1);

            // Write current psum to PMEM
            A_pmem = base + t;
            CEN_pmem = 0;
            WEN_pmem = 0;

            #0.5 clk = 1'b1;
        end

        // Disable OFIFO reads and PMEM writes while allowing final pmem_q write to complete
        #0.5 clk = 1'b0;
        ofifo_rd = 0; CEN_pmem = 1; WEN_pmem = 1;
        #0.5 clk = 1'b1;
        /////////////////////////////////////
      end  // end of chunk loop

      pass_cycles = pass_cycles + (cycle - t0);
    end  // end of pass loop

    act_signed = 0;
    /////////////////////////////////////


    /////// SFU: fold this kij into YMEM ///////
    // Output o uses padded pixel (oy+ky)*18 + (ox+kx) of every pass.
    //   Y0:  YMEM[o]       = (kij > 0 ? YMEM[o] : 0)       + 16*psum(X0_high) + psum(X0_low)
    //   dYf: YMEM[f*256+o] = (kij > 0 ? YMEM[f*256+o] : 0) + psum(dXf)
    // PMEM / YMEM reads land one cycle after the address, so acc / y_acc follow one cycle later.
    t0 = cycle;
    for (o=0; o<len_onij; o=o+1) begin
      oy = o / out_width;
      ox = o % out_width;
      nij = (oy+ky)*in_width + (ox+kx);

      for (f=0; f<n_frame; f=f+1) begin
        // Clear the SFU, read the first psum and the running total
        #0.5 clk = 1'b0;
        sfu_clr = 1;
        CEN_pmem = 0; WEN_pmem = 1; A_pmem = (f == 0) ? nij : (f+1)*len_nij + nij;
        CEN_ymem = (kij == 0); WEN_ymem = 1; A_ymem = f*len_onij + o;
        #0.5 clk = 1'b1;

        if (f == 0) begin
          // Y0: add 16*high and the running total, read the low nibble psum
          #0.5 clk = 1'b0;
          sfu_clr = 0; acc = 1; shift4 = 1; y_acc = (kij > 0);
          A_pmem = len_nij + nij; CEN_ymem = 1;
          #0.5 clk = 1'b1;

          // Y0: add the low nibble psum
          #0.5 clk = 1'b0;
          shift4 = 0; y_acc = 0; CEN_pmem = 1;
          #0.5 clk = 1'b1;
        end
        else begin
          // dYf: add psum(dXf) and the running total
          #0.5 clk = 1'b0;
          sfu_clr = 0; acc = 1; y_acc = (kij > 0);
          CEN_pmem = 1; CEN_ymem = 1;
          #0.5 clk = 1'b1;
        end

        // Write the new total back to YMEM
        #0.5 clk = 1'b0;
        acc = 0; y_acc = 0;
        CEN_ymem = 0; WEN_ymem = 0; A_ymem = f*len_onij + o;
        #0.5 clk = 1'b1;
      end
    end

    #0.5 clk = 1'b0;
    CEN_ymem = 1; WEN_ymem = 1;
    #0.5 clk = 1'b1;

    sfu_cycles = sfu_cycles + (cycle - t0);
    /////////////////////////////////////

  end  // end of kij loop


  /////// SFU: reconstruction Yi = Y0 + dYi ///////
  t0 = cycle;
  for (f=1; f<n_frame; f=f+1) begin
    for (o=0; o<len_onij; o=o+1) begin
      // Clear the SFU, read Y0
      #0.5 clk = 1'b0;
      sfu_clr = 1;
      CEN_ymem = 0; WEN_ymem = 1; A_ymem = o;
      #0.5 clk = 1'b1;

      // Add Y0, read dYf
      #0.5 clk = 1'b0;
      sfu_clr = 0; y_acc = 1;
      A_ymem = f*len_onij + o;
      #0.5 clk = 1'b1;

      // Add dYf
      #0.5 clk = 1'b0;
      CEN_ymem = 1;
      #0.5 clk = 1'b1;

      // Write Yf over dYf
      #0.5 clk = 1'b0;
      y_acc = 0;
      CEN_ymem = 0; WEN_ymem = 0; A_ymem = f*len_onij + o;
      #0.5 clk = 1'b1;
    end
  end

  #0.5 clk = 1'b0;
  CEN_ymem = 1; WEN_ymem = 1;
  #0.5 clk = 1'b1;

  sfu_cycles = sfu_cycles + (cycle - t0);
  /////////////////////////////////////


  ////////// Verify Y0..Y3 in YMEM //////////
  // Read every YMEM word back through the SRAM's read port and compare with y0..y3.txt
  error = 0;

  $display("############ Verification of YMEM (Y0, Y1, Y2, Y3) #############");
  for (f=0; f<n_frame; f=f+1) begin
    $sformat(stringvar, "y%0d.txt", f);
    out_file = $fopen(stringvar, "r");
    if (out_file == 0) $fatal(1, "CANT READ %0s", stringvar);
    out_scan_file = $fscanf(out_file,"%s", captured_data);
    out_scan_file = $fscanf(out_file,"%s", captured_data);
    out_scan_file = $fscanf(out_file,"%s", captured_data);
    frame_error = 0;

    for (i=0; i<len_onij+1; i=i+1) begin
      #0.5 clk = 1'b0;
      if (i < len_onij) begin
        CEN_ymem = 0; WEN_ymem = 1; A_ymem = f*len_onij + i;
      end else begin
        CEN_ymem = 1; WEN_ymem = 1;
      end
      #0.5 clk = 1'b1;

      #0.1;
      if (i > 0) begin
        out_scan_file = $fscanf(out_file,"%256b", answer);
        if (core_instance.ymem_q !== answer) begin
          if (frame_error < 5) begin
            $display("Y%0d %3d-th output featuremap Data ERROR!!", f, i-1);
            $display("ymem_q: %h", core_instance.ymem_q);
            $display("answer: %h", answer);
          end
          frame_error = frame_error + 1;
        end
      end
    end

    if (frame_error == 0) $display("Y%0d: all %0d output featuremaps Data matched! :D", f, len_onij);
    else $display("Y%0d: %0d of %0d output featuremaps Data ERROR!!", f, frame_error, len_onij);
    error = error + frame_error;
    $fclose(out_file);
  end

  ////////// Passes and cycles //////////
  // Conventional: 2 passes per 8-bit frame. Its array cycles use the measured cycles per pass.
  $display("############ Passes and cycles #############");
  $display("Differential: %0d passes (2 for X0 + 1 per dX, x %0d kij), %0d array cycles, %0d SFU cycles",
           passes, len_kij, pass_cycles, sfu_cycles);
  $display("Conventional: %0d passes (2 per frame x %0d frames x %0d kij), %0d array cycles (%0d per pass)",
           2*n_frame*len_kij, n_frame, len_kij, (pass_cycles/passes)*2*n_frame*len_kij, pass_cycles/passes);

  if (error == 0) begin
  	$display("############ No error detected ##############");
  	$display("########### Project Completed !! ############");
  end
  else $display("####### RIP %0d errors #######", error);
  //////////////////////////////////

  for (t=0; t<10; t=t+1) begin
    #0.5 clk = 1'b0;
    #0.5 clk = 1'b1;
  end

  #10 $finish;

end

always @ (posedge clk) begin
   inst_w_q   <= inst_w;
   D_xmem_q   <= D_xmem;
   CEN_xmem_q <= CEN_xmem;
   WEN_xmem_q <= WEN_xmem;
   A_pmem_q   <= A_pmem;
   CEN_pmem_q <= CEN_pmem;
   WEN_pmem_q <= WEN_pmem;
   A_xmem_q   <= A_xmem;
   ofifo_rd_q <= ofifo_rd;
   acc_q      <= acc;
   sfu_wb_q   <= sfu_wb;
   l0_rd_q    <= l0_rd;
   l0_wr_q    <= l0_wr ;
   execute_q  <= execute;
   load_q     <= load;
   // Part 2
   act_signed_q <= act_signed;
   shift4_q     <= shift4;
   y_acc_q      <= y_acc;
   sfu_clr_q    <= sfu_clr;
   CEN_ymem_q   <= CEN_ymem;
   WEN_ymem_q   <= WEN_ymem;
   A_ymem_q     <= A_ymem;
   cycle        <= cycle + 1;
end

endmodule
