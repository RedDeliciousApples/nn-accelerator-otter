`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: Cal Poly
// Engineer: Christian Saliba and Kai Hoag
// 
// Create Date: 11/07/2026 03:43:31 PM
// Design Name: 
// Module Name: accel_mmio_tb
// Project Name: nn-accel-otter
// Target Devices: Basys3 - Artix-7 XC7A35T-1CPG236C
// Tool Versions: Vivado 2026.2
// Description: 
// this is a testbench for the accelerators mmio interface, it checks
// the one-cycle CTRL start pulse and the
// STATUS busy/done bits
// Dependencies: accel_mmio.sv
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module accel_mmio_tb(); 

logic clk, rst;

   logic [31:0] io_addr;
   logic io_wr;
   logic [31:0] io_din;
   logic busy;
   logic done;
   logic start;
   logic [31:0] io_dout;

   accel_mmio dut(
         .clk (clk),
         .rst (rst),
         .io_addr (io_addr),
         .io_wr (io_wr),
         .io_din (io_din),
         .busy (busy),
         .done (done),
         .start (start),
         .io_dout (io_dout)
   );



   
  //clock, 50 mhz   
   initial    
      begin       
         clk = 0;         
         forever  #10 clk = ~clk;    
      end                        
         
   localparam logic [31:0] CTRL_ADDR   = 32'h1101_0000;
   localparam logic [31:0] STATUS_ADDR = 32'h1101_0004;

   integer errors = 0;
   integer start_count = 0;

   
   always @(posedge clk) if (start) start_count = start_count + 1;

   task check(input logic ok, input [639:0] msg);
      begin
         if (!ok) begin
            errors = errors + 1;
            $display("FAIL: %0s (t=%0t)", msg, $time);
         end else
            $display("PASS: %0s", msg);
      end
   endtask

   // store to ctrl, inputs change on the falling edge
   task write_ctrl(input logic [31:0] data);
      begin
         @(negedge clk);
         io_addr = CTRL_ADDR; io_din = data; io_wr = 1;
         @(negedge clk);
         io_wr = 0;
      end
   endtask

   // set the address and sample io_dout
   task read_status(output logic [31:0] value);
      begin
         io_addr = STATUS_ADDR;
         #1 value = io_dout;
      end
   endtask

   logic [31:0] st;
   integer prev_count;

   initial begin
      
      rst = 1; io_wr = 0; io_addr = 0; io_din = 0; busy = 0; done = 0;
      repeat (3) @(negedge clk);
      rst = 0;
      @(negedge clk);

      //after reset nothing is pending
      read_status(st);
      check(start === 1'b0 && st === 32'h0, "after reset: start=0, STATUS=0");

      // CTRL write pulses start for one clock
      prev_count = start_count;
      write_ctrl(32'h1);                       // wr high for one clock, start after
      check(start === 1'b1, "start is high the clock after the write");
      read_status(st);
      check(st[0] === 1'b1, "STATUS.busy already set (start_seen) before the FSM's busy rises");
      @(negedge clk);
      check(start === 1'b0, "start drops after one clock");
      check(start_count === prev_count + 1, "START TEST WAS OK: exactly one start pulse");

      // FSM busy goes high, start_seen clears, STATUS stays busy
      busy = 1;
      repeat (2) @(negedge clk);
      read_status(st);
      check(st[0] === 1'b1 && st[1] === 1'b0, "FSM busy: STATUS = busy, not done");

      // CTRL write while busy shouldn't start
      prev_count = start_count;
      write_ctrl(32'h1);
      repeat (2) @(negedge clk);
      check(start_count === prev_count, "no start pulse while busy");

      //done pulse -> done_flag, busy low
      busy = 0;
      @(negedge clk);
      done = 1;
      @(negedge clk);
      done = 0;
      repeat (4) begin
         @(negedge clk);
         read_status(st);
         check(st[1] === 1'b1 && st[0] === 1'b0, "STATUS = done, stays set while polling");
      end

      // new start clears done
      write_ctrl(32'h1);
      repeat (2) @(negedge clk);
      read_status(st);
      check(st[1] === 1'b0, "new start clears done");
      busy = 1;                               
      @(negedge clk);
      busy = 0; done = 1;
      @(negedge clk);
      done = 0;

      //different address reads as 0
      @(negedge clk);
      io_addr = 32'h1100_C000;
      #1 check(io_dout === 32'h0, "other address reads 0");
      io_addr = CTRL_ADDR;
      #1 check(io_dout === 32'h0, "CTRL address reads 0 (write-only)");

      // store with bit 0 clear must not start
      prev_count = start_count;
      write_ctrl(32'h0);
      repeat (2) @(negedge clk);
      check(start_count === prev_count, "write with bit 0 clear does not start");

      $display("---- done, %0d errors ----", errors);
      $finish;
   end

endmodule
