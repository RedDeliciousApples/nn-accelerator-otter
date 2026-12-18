`timescale 1ns / 1ps
// Matrix x vector engine, int8 in, int32 out. The body is yours.
//
// One job, all over the input stream:
//   1. the vector:  row_beats beats, 8 int8 values each
//   2. the matrix:  rows x row_beats beats, row after row
// Byte 0 of a beat is tdata[7:0]. Byte j of a weight beat multiplies byte j of
// the matching vector beat. All values are SIGNED.
//
// One int32 result per row goes out, two to a beat: the earlier row in
// tdata[31:0], the later one in tdata[63:32]. rows is always even.
// m_axis_tlast = 1 on the last beat of the job, and only there.
//
// Rules
//   - End rows and jobs by COUNTING. Ignore s_axis_tlast: the DMA sets it at the
//     end of the vector transfer and again at the end of the matrix transfer.
//   - Once m_axis_tvalid is 1, hold it, tdata and tlast until m_axis_tready.
//   - Don't accept input you have nowhere to put (s_axis_tready = 0).
//   - After a job, be ready for the next one, which may have other sizes.
//   - row_beats and rows are steady from before a job until it has finished.
module matvec(
    input  logic        aclk,
    input  logic        aresetn,          // synchronous, active LOW

    input  logic [7:0]  row_beats,        // 1..96  (row length / 8)
    input  logic [15:0] rows,             // 2..32000, even

    input  logic [63:0] s_axis_tdata,
    input  logic        s_axis_tlast,
    input  logic        s_axis_tvalid,
    output logic        s_axis_tready,

    output logic [63:0] m_axis_tdata,
    output logic        m_axis_tlast,
    output logic        m_axis_tvalid,
    input  logic        m_axis_tready
);

    // Vector buffer: up to 96 words of 64 bits. Read it combinationally
    // (assign x = vec[index];) so the data is there in the same cycle.
    logic [63:0] vec [0:95];
    logic beat;
    logic [6:0] index;
    logic state; //for now, 0 = load, 1 = calculate
    logic last;
    assign last = (index == row_beats-1);

    logic [15:0] row_count;
    logic row_done, job_done;
    assign row_done = beat && state && last;
    assign job_done = row_done && (row_count == rows - 1);

    logic signed [31:0] acc;
    logic signed [16:0] a0, a1, a2, a3;    // was [31:0]
    logic signed [17:0] b0, b1;
    logic signed [18:0] dot;
    logic signed [18:0] r_dot;
    always_ff @(posedge aclk) begin
        if (s_axis_tready)
            r_dot <= dot;
    end
    (* use_dsp = "yes" *) logic signed [15:0] prod [0:7];
    always_ff @(posedge aclk) begin
        if (s_axis_tready) begin
        for (int i = 0; i < 8; i++)
            prod[i] <= $signed(s_axis_tdata[8*i +: 8]) * $signed(vec[index][8*i +: 8]);
        end
    end
    logic r_calculating_beat; //where r means registred, that is, delayed
    always_ff @(posedge aclk) begin
        if (!aresetn)
            r_calculating_beat <= 0;
        else if (s_axis_tready)     // hold still while the output is blocked
            r_calculating_beat <= state && beat;
    end
    logic r_row_done;

    always_ff @(posedge aclk) begin
        if (!aresetn)
            r_row_done <= 0;
        else if (s_axis_tready)     // hold still while the output is blocked
            r_row_done <= row_done;
    end

    logic r_job_done;
        always_ff @(posedge aclk) begin
        if (!aresetn)
            r_job_done <= 0;
        else if (s_axis_tready)     // hold still while the output is blocked
            r_job_done <= job_done;
    end
    
    logic rr_calculating_beat;
    always_ff @(posedge aclk) begin
        if (!aresetn)
            rr_calculating_beat <= 0;
        else if (s_axis_tready)
            rr_calculating_beat <= r_calculating_beat;
    end

    logic rr_row_done;
    always_ff @(posedge aclk) begin
        if (!aresetn)
            rr_row_done <= 0;
        else if (s_axis_tready)
            rr_row_done <= r_row_done;
    end

    logic rr_job_done;
    always_ff @(posedge aclk) begin
        if (!aresetn)
            rr_job_done <= 0;
        else if (s_axis_tready)
            rr_job_done <= r_job_done;
    end

    assign s_axis_tready = (!m_axis_tvalid || m_axis_tready);
    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            index <= 0;
            state <= 0;
        end
        else if (beat) begin
            if (last) begin //if this is the last beat of the row, reset
            if (job_done) begin
                state <= 0;
            end
            else begin
                state <= 1;
            end
                index <= 0;
            end
            else //otherwise, increment
                index <= index + 1;
        end
    end

    assign beat = s_axis_tvalid & s_axis_tready;

    always_ff @(posedge aclk) begin
        if (beat && !state) begin
            vec[index] <= s_axis_tdata;
        end
    end

    // adder tree over the eight registered products


    always_comb begin
        a0 = prod[0] + prod[1];
        a1 = prod[2] + prod[3];
        a2 = prod[4] + prod[5];
        a3 = prod[6] + prod[7];
        b0 = a0 + a1;
        b1 = a2 + a3;
        dot = b0 + b1;
    end




    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            acc <= 0;
        end
        else if (rr_calculating_beat && s_axis_tready) begin
            if (rr_row_done) begin //if this is the last beat of the row, reset
                acc <= 0;
            end
            else //otherwise, accumulate
                acc <= acc + r_dot;
        end
    end


    logic signed [31:0] row_total;   // only meaningful while row_done
    logic signed [31:0] first;       // earlier row of the pair
    logic               have_first; 

    assign row_total = acc + r_dot;    // includes this beat's products

    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            have_first    <= 0;
            m_axis_tvalid <= 0;
        end
        else begin
            if (m_axis_tready) m_axis_tvalid <= 0;     
            if (rr_row_done && s_axis_tready) begin
                have_first <= !have_first;
                if (!have_first) first <= row_total;
                else begin
                    m_axis_tdata  <= {row_total, first}; 
                    m_axis_tlast <= rr_job_done;
                    m_axis_tvalid <= 1;
                end
            end
        end
    end

    always_ff @(posedge aclk) begin
        if (!aresetn)
            row_count <= 0;
        else if (row_done) begin
            row_count <= row_count + 1;
            if (job_done) begin
                row_count <= 0;
            end
        end
    end


endmodule
