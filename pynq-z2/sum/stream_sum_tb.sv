`timescale 1ns / 1ps
// Random packets with random stalls on both sides.
module stream_sum_tb;
    logic aclk = 0, aresetn = 0;
    always #5 aclk = ~aclk;

    logic [63:0] s_tdata = 0, m_tdata;
    logic [7:0]  s_tkeep = 0, m_tkeep;
    logic        s_tlast = 0, s_tvalid = 0, s_tready;
    logic        m_tlast, m_tvalid, m_tready = 0;
    logic [31:0] sum;

    stream_sum dut (
        .aclk(aclk), .aresetn(aresetn),
        .s_axis_tdata(s_tdata), .s_axis_tkeep(s_tkeep), .s_axis_tlast(s_tlast),
        .s_axis_tvalid(s_tvalid), .s_axis_tready(s_tready),
        .m_axis_tdata(m_tdata), .m_axis_tkeep(m_tkeep), .m_axis_tlast(m_tlast),
        .m_axis_tvalid(m_tvalid), .m_axis_tready(m_tready), .sum(sum));

    int errors = 0, sent = 0, received = 0;
    logic [72:0] in_flight[$];               // {tlast, tkeep, tdata}

    // the receiver is ready about 60% of the time
    always @(negedge aclk) m_tready <= ($urandom_range(9) < 6);

    // every beat must come out once, unchanged and in order
    always @(posedge aclk) if (aresetn) begin
        if (s_tvalid && s_tready === 1'b1) begin
            in_flight.push_back({s_tlast, s_tkeep, s_tdata});
            sent++;
        end
        if (m_tvalid === 1'b1 && m_tready) begin
            received++;
            if (in_flight.size() == 0 || {m_tlast, m_tkeep, m_tdata} !== in_flight.pop_front()) begin
                errors++;
                if (errors < 6) $display("FAIL: output beat %0d is wrong", received);
            end
        end
    end

    task automatic send_packet(int number, int beats, bit half_last);
        logic [31:0] expected = 0;
        for (int i = 0; i < beats; i++) begin
            while ($urandom_range(9) < 3) @(negedge aclk);       // idle gap
            s_tdata  = {$urandom, $urandom};
            s_tlast  = (i == beats - 1);
            s_tkeep  = (s_tlast && half_last) ? 8'h0F : 8'hFF;
            s_tvalid = 1;
            expected += s_tdata[31:0];
            if (s_tkeep[4]) expected += s_tdata[63:32];
            do @(posedge aclk); while (s_tready !== 1'b1);       // wait for the transfer
            @(negedge aclk);
            s_tvalid = 0;
        end
        repeat (5) @(negedge aclk);                              // sum must hold
        if (sum !== expected) begin
            errors++;
            $display("FAIL: packet %0d (%0d beats): sum = %h, expected %h", number, beats, sum, expected);
        end else
            $display("ok: packet %0d (%0d beats), sum = %h", number, beats, sum);
    endtask

    initial begin
        repeat (4) @(negedge aclk);
        aresetn = 1;
        send_packet(1, 8,   0);
        send_packet(2, 1,   0);
        send_packet(3, 1,   1);
        send_packet(4, 100, 1);
        send_packet(5, 512, 0);
        repeat (20) @(negedge aclk);
        if (sent != received) begin errors++; $display("FAIL: %0d beats in, %0d out", sent, received); end
        if (errors == 0) $display("---- stream_sum_tb: ALL PASS ----");
        else             $display("---- stream_sum_tb: %0d ERRORS ----", errors);
        $finish;
    end

    initial begin #200000; $display("FAIL: timeout (is tready ever 1?)"); $finish; end
endmodule
