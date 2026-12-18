`timescale 1ns / 1ps
// PYNQ-Z2 top level. Wraps the unchanged Basys3 OTTER_Wrapper:
//   125 MHz board clock -> 100 MHz, so s_clk stays at 50 MHz
//   btn[0]        reset
//   led[3:0]      predicted digit in binary
//   led4_g        a result has been written
module pynq_z2_top(
    input  logic       sysclk,      // 125 MHz
    input  logic       btn0,
    output logic [3:0] led,
    output logic       led4_g
);
    logic clk_fb, clk_100_raw, clk_100, locked;

    MMCME2_BASE #(
        .CLKIN1_PERIOD    (8.000),
        .CLKFBOUT_MULT_F  (8.000),   // VCO 1000 MHz
        .CLKOUT0_DIVIDE_F (10.000)   // 100 MHz
    ) mmcm (
        .CLKIN1   (sysclk),
        .CLKFBIN  (clk_fb),
        .CLKFBOUT (clk_fb),
        .CLKOUT0  (clk_100_raw),
        .LOCKED   (locked),
        .PWRDWN   (1'b0),
        .RST      (1'b0),
        .CLKFBOUTB(), .CLKOUT0B(), .CLKOUT1(), .CLKOUT1B(), .CLKOUT2(), .CLKOUT2B(),
        .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6()
    );

    BUFG clk_buf (.I(clk_100_raw), .O(clk_100));

    // hold reset until the clock is stable, and synchronize the button
    logic [3:0] rst_sync = 4'hF;
    always_ff @(posedge clk_100 or negedge locked) begin
        if (!locked) rst_sync <= 4'hF;
        else         rst_sync <= {rst_sync[2:0], btn0};
    end

    logic [15:0] leds;

    OTTER_Wrapper otter (
        .clk      (clk_100),
        .buttons  ({1'b0, rst_sync[3], 3'b000}),   // [3] = reset, [4] = interrupt
        .switches (16'b0),
        .leds     (leds),
        .segs     (),
        .an       ()
    );

    // firmware writes a one-hot digit; the board only has four LEDs
    always_comb begin
        led = 4'd0;
        for (int i = 0; i < 10; i++)
            if (leds[i]) led = 4'(i);
    end
    assign led4_g = |leds[9:0];
endmodule
