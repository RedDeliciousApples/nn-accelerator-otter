`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: Cal Poly
// Engineer: Christian Saliba and Kai Hoag
// 
// Create Date: 11/04/2026 10:16:38 AM
// Design Name: 
// Module Name: dot_doer
// Project Name: nn-accel-otter
// Target Devices: Basys3 - Artix-7 XC7A35T-1CPG236C
// Tool Versions: Vivado 2026.2
// Description: 
// Dot-product unit for one neuron: sums the packed MAC results over a row,
// adds the bias, and on layer 1 arithmetic-shifts and clamps to [0, 127].
// layer_sel = 1 selects layer 1 (196 groups), 0 selects layer 2 (8 groups).
// Dependencies: mac4.sv
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

//decideds what layer we are accumulatig
//adds bias
//clamps
//sends ready signal


module dot_doer(
    input logic layer_sel,
    input logic signed [17:0] mac4_result,
    input logic [4:0] shift_amt,
    input clk,
    input rst,
    input start_row,
    input add_en,
    input logic signed [31:0] bias,
    
    output logic neuron_value_ready,
    output logic signed [31:0] neuron_value
);
    
    logic signed [31:0] acc;
    logic signed [31:0] next_sum;
    logic signed [31:0] shifted;
    logic [7:0] group_count;
    logic [7:0] last_group;
    
    assign last_group = layer_sel ? 8'd195 : 8'd7; // count starts at 0
    assign next_sum = acc + {{14{mac4_result[17]}}, mac4_result};
    assign shifted  = next_sum >>> shift_amt;

    // using OR reduction instead of if/else to help with timing
    logic clamp_neg, clamp_big;
    assign clamp_neg = shifted[31];      // shifted < 0
    assign clamp_big = |shifted[31:7];   // shifted > 127 (only when !clamp_neg)
    
    always_ff @(posedge clk) begin
        if (rst) begin
            acc          <= 0;
            group_count  <= 0;
            neuron_value       <= 0;
            neuron_value_ready <= 0;
        end else begin
            neuron_value_ready <= 0;
    
            if (start_row) begin
                acc         <= bias; // start this row with its bias
                group_count <= 0;
            end else if (add_en) begin
                acc         <= next_sum;
                group_count <= group_count + 1'b1;
    
                if (group_count == last_group) begin
                    if (layer_sel) begin
                        // First layer: shift and clamp to 0..127
                        if (clamp_neg)
                            neuron_value <= 32'sd0;
                        else if (clamp_big)
                            neuron_value <= 32'sd127;
                        else
                            neuron_value <= shifted;
                    end else begin
                        // Second layer: keep the full score
                        neuron_value <= next_sum;
                    end
    
                    neuron_value_ready <= 1;
                end
            end
        end
    end
    
    
    
endmodule
