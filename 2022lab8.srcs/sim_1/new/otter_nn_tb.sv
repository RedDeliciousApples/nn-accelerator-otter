`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: Cal Poly
// Engineer: Christian Saliba and Kai Hoag
// 
// Create Date: 11/25/2026 07:30:00 PM
// Design Name: 
// Module Name: otter_nn_tb
// Project Name: nn-accel-otter
// Target Devices: Basys3 - Artix-7 XC7A35T-1CPG236C
// Tool Versions: Vivado 2026.2
// Description: 
// System testbench for the accelerator firmware. Runs the OTTER wrapper with
// the merged firmware+data image, waits for the firmware to write the predicted
// digit to the LEDs, then checks the LEDs, 7-segment and anodes and the SCORES
// left in memory. Set EXPECTED_DIGIT / EXPECTED_SEG / exp_scores for the image.
// Dependencies: Exp6_OTTER_Wrapper_v1_02.sv
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
//////////////////////////////////////////////////////////////////////////////////

module otter_nn_tb();

    localparam integer EXPECTED_DIGIT = 5;       // test image 23, label 5
    localparam [7:0]   EXPECTED_SEG   = 8'h49;   // SEG_DIGIT[5]
    localparam integer SCORES_WORD    = 32'hA800 / 4;

    reg         clk;
    reg  [15:0] switches;
    reg  [4:0]  buttons;
    wire [15:0] leds;
    wire [7:0]  segs;
    wire [3:0]  an;

    OTTER_Wrapper dut (
        .clk      (clk),
        .buttons  (buttons),
        .switches (switches),
        .leds     (leds),
        .segs     (segs),
        .an       (an)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    integer errors;
    integer k;
    integer w;
    integer cycles;
    integer exp_scores [0:9];
    logic [31:0] got;

    initial begin
        errors   = 0;
        switches = 16'h0000;
        buttons  = 5'b01000;
        repeat (8) @(negedge clk);
        buttons  = 5'b00000;

        cycles = 0;
        while ($isunknown(leds) && cycles < 500000) begin
            @(posedge clk);
            cycles = cycles + 1;
        end

        // LEDS, SEGS and ANODES are three separate stores; let them all land
        w = 0;
        while (($isunknown(segs) || $isunknown(an)) && w < 1000) begin
            @(posedge clk);
            w = w + 1;
        end

        if ($isunknown(leds)) begin
            errors = errors + 1;
            $display("FAIL: timeout after %0d cycles, LEDs never written", cycles);
        end else begin
            $display("PASS: LEDs written after %0d clk cycles (~%0d s_clk)", cycles, cycles/2);
        end

        exp_scores[0] = 1184;  exp_scores[1] = -7208; exp_scores[2] = 140;
        exp_scores[3] = -379;  exp_scores[4] = 267;   exp_scores[5] = 9110;
        exp_scores[6] = 2405;  exp_scores[7] = -8271; exp_scores[8] = 1404;
        exp_scores[9] = -292;

        $display("index   memory        expected");
        for (k = 0; k < 10; k = k + 1) begin
            got = dut.my_otter.OTTER_MEMORY.memory[SCORES_WORD + k];
            $display("  %0d    %0d        %0d", k, $signed(got), exp_scores[k]);
            if ($signed(got) !== exp_scores[k]) begin
                errors = errors + 1;
                $display("FAIL: SCORES[%0d] = %0d, expected %0d", k, $signed(got), exp_scores[k]);
            end
        end

        if (leds !== (16'd1 << EXPECTED_DIGIT)) begin
            errors = errors + 1;
            $display("FAIL: leds = %h, expected %h", leds, (16'd1 << EXPECTED_DIGIT));
        end else
            $display("PASS: leds = %h (digit %0d)", leds, EXPECTED_DIGIT);

        if (segs !== EXPECTED_SEG) begin
            errors = errors + 1;
            $display("FAIL: segs = %h, expected %h", segs, EXPECTED_SEG);
        end else
            $display("PASS: segs = %h", segs);

        if (an !== 4'hE) begin
            errors = errors + 1;
            $display("FAIL: an = %h, expected E", an);
        end else
            $display("PASS: an = %h", an);

        if (errors == 0) $display("---- otter_nn_tb: ALL PASS ----");
        else             $display("---- otter_nn_tb: %0d ERRORS ----", errors);
        $finish;
    end

endmodule
