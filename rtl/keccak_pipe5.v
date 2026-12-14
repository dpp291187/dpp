`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Five-stage registered Keccak-f[1600] round pipeline.
// One token carries: valid, context ID, round ID, and state payload.
//
// Supported journal ablations through parameters:
//   9/8/8: G1=9, G2=8, G3=8
//   8/9/8: G1=8, G2=9, G3=8
//   9/9/7: G1=9, G2=9, G3=7
//
// ACTIVITY_CTRL=1 implements valid-qualified synchronous register enables.
// ACTIVITY_CTRL=0 is the always-updating reference during run_i=1.
// No clock gating or FPGA-specific primitives are used.
// -----------------------------------------------------------------------------
module keccak_pipe5 #(
    parameter integer G1 = 9,
    parameter integer G2 = 8,
    parameter integer G3 = 8,
    parameter integer ACTIVITY_CTRL = 1
)(
    input  wire          clk,
    input  wire          rst_n,
    input  wire          run_i,

    input  wire          in_valid_i,
    input  wire [2:0]    in_ctx_i,
    input  wire [4:0]    in_round_i,
    input  wire [1599:0] in_state_i,

    output wire          out_valid_o,
    output wire [2:0]    out_ctx_o,
    output wire [4:0]    out_round_o,
    output wire [1599:0] out_state_o,

    // Measurement/debug wires; no state is added by these outputs.
    output wire [4:0]    stage_valid_o,
    output wire [4:0]    stage_data_en_o
);

    wire v1, v2, v3, v4, v5;
    wire [2:0] c1, c2, c3, c4, c5;
    wire [4:0] r1, r2, r3, r4, r5;
    wire [1599:0] s1_state;
    wire [319:0]  s1_d;
    wire [1599:0] s2_b;
    wire [1599:0] s3_b;
    wire [64*G1-1:0] s3_z1;
    wire [1599:0] s4_b;
    wire [64*(G1+G2)-1:0] s4_z12;
    wire [1599:0] s5_state;
    wire en1, en2, en3, en4, en5;

    // Elaborated parameter contract for the journal's 25-lane chi partition.
    // G1+G2+G3 must equal 25. The provided wrappers only instantiate valid sets.

    keccak_stage1_theta #(
        .ACTIVITY_CTRL(ACTIVITY_CTRL)
    ) u_s1 (
        .clk(clk), .rst_n(rst_n), .run_i(run_i),
        .valid_i(in_valid_i), .ctx_i(in_ctx_i), .round_i(in_round_i),
        .state_i(in_state_i),
        .valid_o(v1), .ctx_o(c1), .round_o(r1), .state_o(s1_state), .d_o(s1_d),
        .data_en_o(en1)
    );

    keccak_stage2_theta_rhopi #(
        .ACTIVITY_CTRL(ACTIVITY_CTRL)
    ) u_s2 (
        .clk(clk), .rst_n(rst_n), .run_i(run_i),
        .valid_i(v1), .ctx_i(c1), .round_i(r1),
        .state_i(s1_state), .d_i(s1_d),
        .valid_o(v2), .ctx_o(c2), .round_o(r2), .b_o(s2_b),
        .data_en_o(en2)
    );

    keccak_stage3_chi_g1 #(
        .G1(G1), .ACTIVITY_CTRL(ACTIVITY_CTRL)
    ) u_s3 (
        .clk(clk), .rst_n(rst_n), .run_i(run_i),
        .valid_i(v2), .ctx_i(c2), .round_i(r2), .b_i(s2_b),
        .valid_o(v3), .ctx_o(c3), .round_o(r3), .b_o(s3_b), .z1_o(s3_z1),
        .data_en_o(en3)
    );

    keccak_stage4_chi_g2 #(
        .G1(G1), .G2(G2), .ACTIVITY_CTRL(ACTIVITY_CTRL)
    ) u_s4 (
        .clk(clk), .rst_n(rst_n), .run_i(run_i),
        .valid_i(v3), .ctx_i(c3), .round_i(r3), .b_i(s3_b), .z1_i(s3_z1),
        .valid_o(v4), .ctx_o(c4), .round_o(r4), .b_o(s4_b), .z12_o(s4_z12),
        .data_en_o(en4)
    );

    keccak_stage5_chi_g3_iota #(
        .G1(G1), .G2(G2), .G3(G3), .ACTIVITY_CTRL(ACTIVITY_CTRL)
    ) u_s5 (
        .clk(clk), .rst_n(rst_n), .run_i(run_i),
        .valid_i(v4), .ctx_i(c4), .round_i(r4), .b_i(s4_b), .z12_i(s4_z12),
        .valid_o(v5), .ctx_o(c5), .round_o(r5), .state_o(s5_state),
        .data_en_o(en5)
    );

    assign out_valid_o = v5;
    assign out_ctx_o   = c5;
    assign out_round_o = r5;
    assign out_state_o = s5_state;

    assign stage_valid_o   = {v5, v4, v3, v2, v1};
    assign stage_data_en_o = {en5, en4, en3, en2, en1};

endmodule

`default_nettype wire
