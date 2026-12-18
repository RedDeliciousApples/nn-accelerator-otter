`timescale 1ns / 1ps
// Sits between the DMA's MM2S and S2MM streams, where the FIFO was.
// Data passes through unchanged; the module adds up what goes by.
//
// A "beat" is transferred on a rising clock edge where s_axis_tvalid and
// s_axis_tready are both 1. A "packet" ends with the beat that has tlast = 1.
//
// sum must be: the total, modulo 2^32, of every 32-bit half of tdata whose
// tkeep bits are set (tkeep[3:0] = low half, tkeep[7:4] = high half; a half is
// always fully kept or fully dropped), over all beats of the current packet.
// After a packet ends, sum holds that total until the next packet's first beat,
// which starts a new total.
module stream_sum(
    input  logic        aclk,
    input  logic        aresetn,          // synchronous, active LOW

    // input stream (from the DMA)
    input  logic [63:0] s_axis_tdata,
    input  logic [7:0]  s_axis_tkeep,
    input  logic        s_axis_tlast,
    input  logic        s_axis_tvalid,
    output logic        s_axis_tready,

    // output stream (back to the DMA)
    output logic [63:0] m_axis_tdata,
    output logic [7:0]  m_axis_tkeep,
    output logic        m_axis_tlast,
    output logic        m_axis_tvalid,
    input  logic        m_axis_tready,

    output logic [31:0] sum
);

    // TODO 1: pass the stream through. Which of the five signals goes backwards?
    assign s_axis_tready = m_axis_tready;
    assign m_axis_tdata = s_axis_tdata;
    assign m_axis_tkeep = s_axis_tkeep;
    assign m_axis_tlast = s_axis_tlast;
    assign m_axis_tvalid = s_axis_tvalid;
    // TODO 2: a signal that is 1 only when a beat actually transfers.
    logic beat;
    assign beat = s_axis_tvalid & s_axis_tready;

    // TODO 3: what this beat adds (mind tkeep).
    logic [31:0] add;
    logic new_packet;
    assign add = (s_axis_tkeep[3:0] ? s_axis_tdata[31:0] : 0) + (s_axis_tkeep[7:4] ? s_axis_tdata[63:32] : 0);

    // TODO 4: the accumulator, including starting over after tlast.
    //tlast tells you the current beat is the last one, but you need to act on that at the next beat.

    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            sum <= 0;
            new_packet <= 0;
        end
        else if (beat) begin
             if (new_packet) sum <= add;
             else sum <= sum + add;
             new_packet <= s_axis_tlast;
        end

    end

endmodule
