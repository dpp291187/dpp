`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Main journal/ASIC synthesis top for fixed 64-bit SHA3-256 messages.
//
// - Up to five independent 64-bit messages are accepted in one batch.
// - valid_mask_i selects K=1..5 occupied contexts without changing the bitstream.
// - Compact 64-bit messages are latched; padded 1600-bit states are generated
//   combinationally for the first round.
// - The five-stage Keccak core then circulates states by direct feedback.
// - Final 256-bit digests are buffered per context for software/MMIO access.
//
// This wrapper is intentionally free of FPGA primitives and clock gating.
// -----------------------------------------------------------------------------
module sha3_256_5ctx_top #(
    parameter integer G1 = 9,
    parameter integer G2 = 8,
    parameter integer G3 = 8,
    parameter integer ACTIVITY_CTRL = 1
)(
    input  wire          clk,
    input  wire          rst_n,
    input  wire          start_i,
    input  wire [4:0]    valid_mask_i,
    input  wire [63:0]   msg0_i,
    input  wire [63:0]   msg1_i,
    input  wire [63:0]   msg2_i,
    input  wire [63:0]   msg3_i,
    input  wire [63:0]   msg4_i,

    output wire          ready_o,
    output wire          busy_o,
    output wire          batch_done_o,
    output wire [4:0]    done_mask_o,
    output reg  [4:0]    digest_valid_mask_o,
    output reg  [255:0]  digest0_o,
    output reg  [255:0]  digest1_o,
    output reg  [255:0]  digest2_o,
    output reg  [255:0]  digest3_o,
    output reg  [255:0]  digest4_o,

    output wire [4:0]    stage_valid_o,
    output wire [4:0]    stage_data_en_o,
    output wire          launch_cycle_o,
    output wire          launch_valid_o,
    output wire [2:0]    launch_ctx_o,
    output wire [4:0]    launch_round_o
);

    reg [63:0] msg0_q, msg1_q, msg2_q, msg3_q, msg4_q;
    wire [1599:0] state0_init, state1_init, state2_init, state3_init, state4_init;
    wire final_valid;
    wire [2:0] final_ctx;
    wire [1599:0] final_state;
    wire [255:0] final_digest;
    wire accept_start;

    assign accept_start = start_i & ready_o & (|valid_mask_i);

    sha3_256_pad64 u_pad0 (.msg_i(msg0_q), .state_o(state0_init));
    sha3_256_pad64 u_pad1 (.msg_i(msg1_q), .state_o(state1_init));
    sha3_256_pad64 u_pad2 (.msg_i(msg2_q), .state_o(state2_init));
    sha3_256_pad64 u_pad3 (.msg_i(msg3_q), .state_o(state3_init));
    sha3_256_pad64 u_pad4 (.msg_i(msg4_q), .state_o(state4_init));

    sha3_256_digest u_digest (
        .state_i(final_state),
        .digest_o(final_digest)
    );

    keccak_f1600_5ctx #(
        .G1(G1), .G2(G2), .G3(G3), .ACTIVITY_CTRL(ACTIVITY_CTRL)
    ) u_core (
        .clk(clk), .rst_n(rst_n), .start_i(start_i), .valid_mask_i(valid_mask_i),
        .state0_i(state0_init), .state1_i(state1_init), .state2_i(state2_init),
        .state3_i(state3_init), .state4_i(state4_init),
        .ready_o(ready_o), .busy_o(busy_o), .batch_done_o(batch_done_o),
        .done_mask_o(done_mask_o),
        .final_valid_o(final_valid), .final_ctx_o(final_ctx), .final_state_o(final_state),
        .stage_valid_o(stage_valid_o), .stage_data_en_o(stage_data_en_o),
        .launch_cycle_o(launch_cycle_o), .launch_valid_o(launch_valid_o),
        .launch_ctx_o(launch_ctx_o), .launch_round_o(launch_round_o)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            msg0_q <= 64'b0; msg1_q <= 64'b0; msg2_q <= 64'b0;
            msg3_q <= 64'b0; msg4_q <= 64'b0;
            digest_valid_mask_o <= 5'b00000;
            digest0_o <= 256'b0; digest1_o <= 256'b0; digest2_o <= 256'b0;
            digest3_o <= 256'b0; digest4_o <= 256'b0;
        end else begin
            if (accept_start) begin
                msg0_q <= msg0_i;
                msg1_q <= msg1_i;
                msg2_q <= msg2_i;
                msg3_q <= msg3_i;
                msg4_q <= msg4_i;
                // Keep prior digest data to avoid unnecessary switching; validity
                // is the architectural indication of which outputs belong to batch.
                digest_valid_mask_o <= 5'b00000;
            end

            if (final_valid) begin
                case (final_ctx)
                    3'd0: begin digest0_o <= final_digest; digest_valid_mask_o[0] <= 1'b1; end
                    3'd1: begin digest1_o <= final_digest; digest_valid_mask_o[1] <= 1'b1; end
                    3'd2: begin digest2_o <= final_digest; digest_valid_mask_o[2] <= 1'b1; end
                    3'd3: begin digest3_o <= final_digest; digest_valid_mask_o[3] <= 1'b1; end
                    3'd4: begin digest4_o <= final_digest; digest_valid_mask_o[4] <= 1'b1; end
                    default: begin end
                endcase
            end
        end
    end

endmodule

`default_nettype wire
