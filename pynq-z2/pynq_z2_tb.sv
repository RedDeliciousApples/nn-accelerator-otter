`timescale 1ns / 1ps
// Runs the whole Z2 top (MMCM + wrapper + firmware) until the result LED lights.
module pynq_z2_tb;
    localparam logic [3:0] EXPECTED_DIGIT = 4'd5;   // test image 23

    logic sysclk = 0;
    logic btn0 = 0;
    logic [3:0] led;
    logic led4_g;

    always #4 sysclk = ~sysclk;                      // 125 MHz

    pynq_z2_top dut (.sysclk(sysclk), .btn0(btn0), .led(led), .led4_g(led4_g));

    initial begin
        wait (led4_g === 1'b1);
        #100;
        if (led === EXPECTED_DIGIT) $display("PASS: led = %0d", led);
        else                        $display("FAIL: led = %0d, expected %0d", led, EXPECTED_DIGIT);
        $finish;
    end

    initial begin
        #100_000_000;
        $display("FAIL: timeout, led4_g never lit");
        $finish;
    end
endmodule
