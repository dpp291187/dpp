`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Five-context interleaved Keccak-f[1600] scheduler around the five-stage pipe.
//
// Scheduling policy follows the journal architecture exactly:
//   slot 0,1,2,3,4 are visited in a fixed five-cycle group;
//   after slot 4, round increments;
//   a context's S5 output is aligned with its next visit to S1 and is fed back
//   directly, so no 5 x 1600-bit context-state RAM/register bank is required.
//
// Initial states state0_i...state4_i must remain stable while round 0 is loaded
// (five launch slots). The SHA3 wrapper in this project satisfies this by
// latching only the compact 64-bit messages and generating padded states.
//
// This module emits final round-23 states as a stream; it does not store five
// 1600-bit final states, keeping the core register cost close to the analytical
// R1/R2/R3/R4/R5 payload model used in the paper.
// -----------------------------------------------------------------------------
module keccak_f1600_5ctx #(
    parameter integer G1 = 9,
    parameter integer G2 = 8,
    parameter integer G3 = 8,
    parameter integer ACTIVITY_CTRL = 1
)(
    input  wire          clk,
    input  wire          rst_n,
    input  wire          start_i,
    input  wire [4:0]    valid_mask_i,
    input  wire [1599:0] state0_i,
    input  wire [1599:0] state1_i,
    input  wire [1599:0] state2_i,
    input  wire [1599:0] state3_i,
    input  wire [1599:0] state4_i,

    output reg           ready_o,
    output reg           busy_o,
    output reg           batch_done_o,
    output reg  [4:0]    done_mask_o,

    output wire          final_valid_o,
    output wire [2:0]    final_ctx_o,
    output wire [1599:0] final_state_o,

    // Debug/measurement signals. They are combinational taps only.
    output wire [4:0]    stage_valid_o,
    output wire [4:0]    stage_data_en_o,
    output wire          launch_cycle_o,
    output wire          launch_valid_o,
    output wire [2:0]    launch_ctx_o,
    output wire [4:0]    launch_round_o
);

    reg [4:0] active_mask;
    reg [2:0] slot_ctr;
    reg [4:0] round_ctr;
    reg       launching;

    reg [1599:0] initial_state_sel;
    reg [1599:0] feedback_state_sel;

    wire pipe_run;
    wire pipe_in_valid;
    wire [2:0] pipe_in_ctx;
    wire [4:0] pipe_in_round;
    wire [1599:0] pipe_in_state;

    wire pipe_out_valid;
    wire [2:0] pipe_out_ctx;
    wire [4:0] pipe_out_round;
    wire [1599:0] pipe_out_state;

    wire feedback_match;
    wire accept_start;
    wire [4:0] final_onehot;
    wire [4:0] done_mask_with_current;

    assign accept_start = start_i & ready_o & (|valid_mask_i);
    assign pipe_run     = busy_o;

    assign launch_cycle_o = busy_o & launching;
    assign launch_ctx_o   = slot_ctr;
    assign launch_round_o = round_ctr;

    // On round 0, launch the externally held initial state for this slot.
    // On later rounds, direct feedback from S5 must be present and context-aligned.
    assign feedback_match = pipe_out_valid &&
                            (pipe_out_ctx == slot_ctr) &&
                            (pipe_out_round + 5'd1 == round_ctr);

    assign pipe_in_valid = (busy_o && launching) ?
                           (active_mask[slot_ctr] &&
                            ((round_ctr == 5'd0) || feedback_match)) : 1'b0;

    assign pipe_in_ctx   = slot_ctr;
    assign pipe_in_round = round_ctr;
    assign pipe_in_state = (round_ctr == 5'd0) ? initial_state_sel : feedback_state_sel;

    assign launch_valid_o = pipe_in_valid;

    always @* begin
        case (slot_ctr)
            3'd0: initial_state_sel = state0_i;
            3'd1: initial_state_sel = state1_i;
            3'd2: initial_state_sel = state2_i;
            3'd3: initial_state_sel = state3_i;
            3'd4: initial_state_sel = state4_i;
            default: initial_state_sel = 1600'b0;
        endcase

        // The feedback path is only functionally used when feedback_match=1.
        feedback_state_sel = pipe_out_state;
    end

    keccak_pipe5 #(
        .G1(G1), .G2(G2), .G3(G3), .ACTIVITY_CTRL(ACTIVITY_CTRL)
    ) u_pipe5 (
        .clk(clk), .rst_n(rst_n), .run_i(pipe_run),
        .in_valid_i(pipe_in_valid),
        .in_ctx_i(pipe_in_ctx),
        .in_round_i(pipe_in_round),
        .in_state_i(pipe_in_state),
        .out_valid_o(pipe_out_valid),
        .out_ctx_o(pipe_out_ctx),
        .out_round_o(pipe_out_round),
        .out_state_o(pipe_out_state),
        .stage_valid_o(stage_valid_o),
        .stage_data_en_o(stage_data_en_o)
    );

    assign final_valid_o = pipe_out_valid && (pipe_out_round == 5'd23);
    assign final_ctx_o   = pipe_out_ctx;
    assign final_state_o = pipe_out_state;
    assign final_onehot  = final_valid_o ? (5'b00001 << pipe_out_ctx) : 5'b00000;
    assign done_mask_with_current = done_mask_o | final_onehot;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ready_o      <= 1'b1;
            busy_o       <= 1'b0;
            batch_done_o <= 1'b0;
            active_mask  <= 5'b00000;
            done_mask_o  <= 5'b00000;
            slot_ctr     <= 3'd0;
            round_ctr    <= 5'd0;
            launching    <= 1'b0;
        end else begin
            batch_done_o <= 1'b0;

            if (accept_start) begin
                // LOAD -> RUN. First actual S1 launch occurs on the next edge.
                ready_o      <= 1'b0;
                busy_o       <= 1'b1;
                active_mask  <= valid_mask_i;
                done_mask_o  <= 5'b00000;
                slot_ctr     <= 3'd0;
                round_ctr    <= 5'd0;
                launching    <= 1'b1;
            end else if (busy_o) begin
                // Track only final round completions; intermediate states circulate
                // through the direct S5-to-S1 feedback path.
                if (final_valid_o) begin
                    done_mask_o <= done_mask_with_current;

                    if (done_mask_with_current == active_mask) begin
                        batch_done_o <= 1'b1;
                        busy_o       <= 1'b0;
                        ready_o      <= 1'b1;
                        launching    <= 1'b0;
                    end
                end

                if (launching) begin
                    if (slot_ctr == 3'd4) begin
                        slot_ctr <= 3'd0;
                        if (round_ctr == 5'd23) begin
                            // All round-23 slots have been issued. Keep the pipeline
                            // running only to drain the final tokens.
                            launching <= 1'b0;
                        end else begin
                            round_ctr <= round_ctr + 5'd1;
                        end
                    end else begin
                        slot_ctr <= slot_ctr + 3'd1;
                    end
                end
            end
        end
    end

`ifdef KECCAK_SIM_ASSERT
    // Optional simulation-only safety check for the journal's feedback/context invariant.
    always @(posedge clk) begin
        if (rst_n && busy_o && launching && (round_ctr != 5'd0) && active_mask[slot_ctr]) begin
            if (!feedback_match) begin
                $display("ERROR: feedback mismatch at time %0t ctx=%0d round=%0d; pipe valid=%b ctx=%0d round=%0d",
                         $time, slot_ctr, round_ctr, pipe_out_valid, pipe_out_ctx, pipe_out_round);
                $stop;
            end
        end
    end
`endif

endmodule

`default_nettype wire
