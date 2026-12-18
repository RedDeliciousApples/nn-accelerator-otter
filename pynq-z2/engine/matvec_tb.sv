`timescale 1ns / 1ps
// Jobs from tiny to real sizes, each first without stalls, then with random
// stalls on both sides, then with a very slow receiver. Stops at the first failure.
module matvec_tb;
    logic aclk = 0, aresetn = 0;
    always #5 aclk = ~aclk;

    logic [7:0]  row_beats = 1;
    logic [15:0] rows = 2;
    logic [63:0] s_tdata = 0, m_tdata;
    logic        s_tlast = 0, s_tvalid = 0, s_tready;
    logic        m_tlast, m_tvalid, m_tready = 0;

    matvec dut (
        .aclk(aclk), .aresetn(aresetn), .row_beats(row_beats), .rows(rows),
        .s_axis_tdata(s_tdata), .s_axis_tlast(s_tlast),
        .s_axis_tvalid(s_tvalid), .s_axis_tready(s_tready),
        .m_axis_tdata(m_tdata), .m_axis_tlast(m_tlast),
        .m_axis_tvalid(m_tvalid), .m_axis_tready(m_tready));

    bit stalls = 0, slow = 0;
    int cycle = 0;
    int job = 0, errors = 0, got_rows = 0;
    int expected[$];
    logic [63:0] vector[96];

    task automatic fail(string why);
        errors++;
        if (errors <= 6) $display("FAIL: job %0d: %s", job, why);
    endtask

    always @(negedge aclk) begin
        cycle++;
        m_tready <= slow ? (cycle % 20 == 0) : !stalls || ($urandom_range(9) < 5);
    end

    // receiver: check results, tlast, and that a waiting output stays put
    logic        held = 0, held_last;
    logic [63:0] held_data;
    always @(posedge aclk) if (aresetn) begin
        if (held && (m_tvalid !== 1'b1 || m_tdata !== held_data || m_tlast !== held_last))
            fail("output changed while m_axis_tready was 0");
        held      <= (m_tvalid === 1'b1 && !m_tready);
        held_data <= m_tdata;
        held_last <= m_tlast;
        if (m_tvalid === 1'b1 && m_tready) begin
            for (int h = 0; h < 2; h++) begin
                if (expected.size() == 0) fail("more results than rows");
                else begin
                    automatic int want = expected.pop_front();
                    automatic int got = $signed(m_tdata[32*h +: 32]);
                    if (got !== want || $isunknown(m_tdata[32*h +: 32]))
                        fail($sformatf("row %0d: got %0d, expected %0d", got_rows, got, want));
                    got_rows++;
                end
            end
            if (m_tlast !== (expected.size() == 0))
                fail($sformatf("tlast = %b after row %0d", m_tlast, got_rows - 1));
        end
    end

    function automatic logic [63:0] random_beat(bit extreme);
        for (int b = 0; b < 8; b++)
            random_beat[8*b +: 8] = extreme ? -8'sd127 : 8'($urandom_range(254) - 127);
    endfunction

    task automatic send(logic [63:0] data, bit last);
        if (stalls) while ($urandom_range(9) < 3) @(negedge aclk);
        s_tdata = data; s_tlast = last; s_tvalid = 1;
        do @(posedge aclk); while (s_tready !== 1'b1);
        @(negedge aclk);
        s_tvalid = 0; s_tlast = 0;
    endtask

    task automatic run_job(int beats, int n_rows, bit extreme);
        job++; got_rows = 0;
        $display("job %0d: row_beats = %0d, rows = %0d, %s", job, beats, n_rows,
                 slow ? "slow receiver" : stalls ? "with stalls" : "no stalls");
        row_beats = beats; rows = n_rows;
        for (int i = 0; i < beats; i++) begin
            vector[i] = random_beat(extreme);
            send(vector[i], i == beats - 1);
        end
        for (int r = 0; r < n_rows; r++) begin
            logic [63:0] weights[96];
            int sum = 0;
            for (int i = 0; i < beats; i++) begin
                weights[i] = random_beat(extreme);
                for (int b = 0; b < 8; b++)
                    sum += $signed(weights[i][8*b +: 8]) * $signed(vector[i][8*b +: 8]);
            end
            expected.push_back(sum);           // before the beats that complete it
            for (int i = 0; i < beats; i++)
                send(weights[i], r == n_rows - 1 && i == beats - 1);
        end
        fork : waiting
            wait (expected.size() == 0);
            repeat (2000) @(negedge aclk);
        join_any
        disable waiting;
        if (expected.size() != 0) fail($sformatf("%0d results never came out", expected.size()));
        repeat (5) @(negedge aclk);
        if (errors != 0) finish_tb();
    endtask

    task automatic finish_tb();
        if (errors == 0) $display("---- matvec_tb: ALL PASS ----");
        else             $display("---- matvec_tb: FAILED at job %0d ----", job);
        $finish;
    endtask

    initial begin
        repeat (4) @(negedge aclk);
        aresetn = 1;
        for (int pass = 0; pass < 3; pass++) begin
            stalls = (pass == 1);
            slow   = (pass == 2);
            run_job(1, 2, 0);       // one weight beat per row
            run_job(4, 2, 0);       // longer rows
            run_job(4, 6, 0);       // several output beats
            run_job(1, 8, 0);       // results arrive as fast as they can
            run_job(36, 8, 0);      // 288 wide
            run_job(96, 4, 1);      // 768 wide, largest values
            run_job(36, 288, 0);    // a real layer matrix
        end
        finish_tb();
    end

    // catches an engine that never accepts input
    initial begin
        #5_000_000;
        fail("timeout (is s_axis_tready ever 1?)");
        finish_tb();
    end
endmodule
