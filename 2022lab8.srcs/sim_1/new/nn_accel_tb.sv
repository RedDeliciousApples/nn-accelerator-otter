`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: Cal Poly
// Engineer: Christian Saliba and Kai Hoag
// 
// Create Date: 11/20/2026 11:03:24 AM
// Design Name: 
// Module Name: nn_accel_tb
// Project Name: nn-accel-otter
// Target Devices: Basys3 - Artix-7 XC7A35T-1CPG236C
// Tool Versions: Vivado 2026.2
// Description: 
// Full testbench for nn_accel. it loads the exported data image into a
// behavioral memory, runs the network, and checks the 10 scores.
// Dependencies: nn_accel.sv
// 
// Revision:
// Revision 0.02 - General cleanup of displyed text
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module nn_accel_tb();

    localparam logic [31:0] CTRL_ADDR   = 32'h1101_0000;
    localparam logic [31:0] STATUS_ADDR = 32'h1101_0004;

    localparam int HIDDEN_W_ADDR     = 32'h4000;
    localparam int HIDDEN_B_ADDR     = 32'hA200;
    localparam int OUTPUT_W_ADDR     = 32'hA280;
    localparam int OUTPUT_B_ADDR     = 32'hA3C0;
    localparam int HIDDEN_SHIFT_ADDR = 32'hA3E8;
    localparam int IMAGE_ADDR        = 32'hA400;
    localparam int SCORES_ADDR       = 32'hA800;

    logic        clk;
    logic        rst;
    logic [31:0] io_addr;
    logic        io_wr;
    logic [31:0] io_din;
    logic [31:0] io_dout;

    logic [31:0] mem_addr;
    logic        mem_rden;
    logic        mem_we;
    logic [31:0] mem_din;
    logic [31:0] mem_dout;
    logic        busy;

    nn_accel dut (
        .clk      (clk),
        .rst      (rst),
        .io_addr  (io_addr),
        .io_wr    (io_wr),
        .io_din   (io_din),
        .io_dout  (io_dout),
        .mem_dout (mem_dout),
        .mem_addr (mem_addr),
        .mem_rden (mem_rden),
        .mem_we   (mem_we),
        .mem_din  (mem_din),
        .busy     (busy)
    );

    // memory for the accelerator, 64kB, 16k words
    logic [31:0] mem [0:16383];

    always_ff @(posedge clk) begin
        if (mem_we)   mem[mem_addr[15:2]] <= mem_din;
        if (mem_rden) mem_dout <= mem[mem_addr[15:2]];
    end
    //50 mhz clk
    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    string mem_file;

    function automatic bit file_exists(input string path);
        integer fd;
        begin
            //yes, systemverilog can do fopen! amazing! (only in simulation, of course)
            fd = $fopen(path, "r");
            file_exists = (fd != 0);
            if (fd != 0) $fclose(fd);
        end
    endfunction
    //load mem file, default is otter_data.mem
    initial begin
        if (!$value$plusargs("MEM=%s", mem_file)) begin
            if (file_exists("otter_data.mem"))
                mem_file = "otter_data.mem";
            else
                mem_file = "../../../../training-tools/artifacts/firmware/otter_data.mem";
        end
        $readmemh(mem_file, mem, 0, 16383);
        $display("nn_accel_tb: loaded %0s", mem_file);
    end

    logic signed [31:0] hidden_ref [0:31];
    logic signed [31:0] ref_scores [0:9];
    //read byte, sign extended to 32 bits
    function automatic logic signed [7:0] rdb(input integer addr);
        logic [31:0] word;
        integer off;
        begin
            word = mem[addr / 4];
            off  = addr % 4;
            rdb  = $signed(word[off*8 +: 8]);
        end
    endfunction
    //read word, 32 bits
    function automatic logic signed [31:0] rdw(input integer addr);
        rdw = mem[addr / 4];
    endfunction

    task compute_reference;
        integer n, i, j, kk;
        logic signed [31:0] sum;
        logic signed [31:0] sh;
        logic signed [7:0]  w8, x8;
        // a refence implemention of the network in verilog
        begin
            sh = rdw(HIDDEN_SHIFT_ADDR);
            for (n = 0; n < 32; n = n + 1) begin
                sum = rdw(HIDDEN_B_ADDR + 4*n);
                for (i = 0; i < 784; i = i + 1) begin
                    w8 = rdb(HIDDEN_W_ADDR + n*784 + i);
                    x8 = rdb(IMAGE_ADDR + i);
                    sum = sum + ($signed(w8) * $signed(x8));
                end
                sum = sum >>> sh;
                if (sum < 0) sum = 0;
                else if (sum > 127) sum = 127;
                hidden_ref[n] = sum;
            end
            for (kk = 0; kk < 10; kk = kk + 1) begin
                sum = rdw(OUTPUT_B_ADDR + 4*kk);
                for (j = 0; j < 32; j = j + 1) begin
                    w8 = rdb(OUTPUT_W_ADDR + kk*32 + j);
                    sum = sum + ($signed(w8) * $signed(hidden_ref[j]));
                end
                ref_scores[kk] = sum;
            end
        end
    endtask

    integer      errors = 0;
    integer      k;
    integer      cycles;
    logic [31:0] st;
    logic [31:0] got;

    initial begin
        rst = 1; io_addr = 0; io_din = 0; io_wr = 0;
        repeat (4) @(negedge clk);
        rst = 0;
        @(negedge clk);

        io_addr = CTRL_ADDR; io_din = 32'h1; io_wr = 1;
        @(negedge clk);
        io_wr = 0;

        io_addr = STATUS_ADDR;
        cycles = 0;
        st = 32'h0;
        while (st[1] !== 1'b1 && cycles < 200000) begin
            @(negedge clk);
            st = io_dout;
            cycles = cycles + 1;
        end

        if (st[1] !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL: timeout after %0d cycles", cycles, st);
        end else begin
            $display("PASS: accelerator done after %0d cycles", cycles);
        end

        compute_reference();

        $display("index   accelerator        reference");
        for (k = 0; k < 10; k = k + 1) begin
            got = mem[(SCORES_ADDR / 4) + k];
            $display("  %0d    %0d         %0d", k, $signed(got), ref_scores[k]);
            if ($signed(got) !== ref_scores[k]) begin
                errors = errors + 1;
                $display("FAIL: SCORES[%0d] = %0d, expected %0d", k, $signed(got), ref_scores[k]);
            end
        end

        if (errors == 0) $display("---- nn_accel: ALL PASS ----");
        else             $display("---- nn_accel: %0d ERRORS ----", errors);
        $finish;
    end

endmodule
