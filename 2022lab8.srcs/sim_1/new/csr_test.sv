`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: Cal Poly
// Engineer: Christian Saliba and Kai Hoag
// 
// Create Date: 02/26/2026 01:16:15 PM
// Design Name: 
// Module Name: csr_test
// Project Name: nn-accel-otter
// Target Devices: Basys3 - Artix-7 XC7A35T-1CPG236C
// Tool Versions: Vivado 2026.2
// Description: 
// Testbench that checks the CSR
// (mepc/mtvec/mstatus) path.
// not self-checking, requires using the waveform viewer
// Dependencies: CSR_v1_05.sv
// 
// Revision:
// Revision 0.01 - File Created 
// Additional Comments:
// part of lab 8 for CPE 233
//////////////////////////////////////////////////////////////////////////////////

module csr_test(); 

   reg [15:0] switches; 
   reg [4:0] buttons;
   reg clk; 
   wire [15:0] leds; 
   wire [7:0] segs; 
   wire [3:0] an; 


CSR my_csr(
    .CLK        (clk),
    .RST        (reset),
    .MRET_EXEC  (mret_exec),
    .INT_TAKEN  (int_taken),
    .ADDR       (12'b0),
    .PC         (pc_out),
    .WD         (result),
    .WR_EN      (csr_WE),
    .RD         (csr_RD),
    .CSR_MEPC   (mepc),
    .CSR_MTVEC  (mtvec),
    .CSR_MSTATUS_MIE (mstatus_3) );

   
  //50 mhz clock   
   initial    
      begin       
         clk = 0;   
         forever  #10 clk = ~clk;    
      end                        
         
   initial        
   begin           
      buttons = 5'b01000;    
      switches = 16'h0000;
      #80;

      buttons = 5'b00000;    
      #80;
      buttons = 5'b01000;
      #80;
      buttons = 5'b10000;
      #20000;
      buttons = 5'b00000;
      #1500;
      $finish;
    end

endmodule

