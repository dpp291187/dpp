`timescale 1ns/1ps
`default_nettype none

// ASIC/FPGA ablation wrapper:
// same 8/9/8 partition as sha3_256_top_898_ctrl,
// but stage activity control disabled.
module sha3_256_top_898_always (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start_i,
    input  wire [4:0]   valid_mask_i,
    input  wire [63:0]  msg0_i,
    input  wire [63:0]  msg1_i,
    input  wire [63:0]  msg2_i,
    input  wire [63:0]  msg3_i,
    input  wire [63:0]  msg4_i,

    output wire         ready_o,
    output wire         busy_o,
    output wire         batch_done_o,
    output wire [4:0]   done_mask_o,
    output wire [4:0]   digest_valid_mask_o,
    output wire [255:0] digest0_o,
    output wire [255:0] digest1_o,
    output wire [255:0] digest2_o,
    output wire [255:0] digest3_o,
    output wire [255:0] digest4_o,

    output wire [4:0]   stage_valid_o,
    output wire [4:0]   stage_data_en_o,
    output wire         launch_cycle_o,
    output wire         launch_valid_o,
    output wire [2:0]   launch_ctx_o,
    output wire [4:0]   launch_round_o
);

    sha3_256_5ctx_top #(
        .G1(8),
        .G2(9),
        .G3(8),
        .ACTIVITY_CTRL(0)
    ) u_top (
        .clk(clk),
        .rst_n(rst_n),
        .start_i(start_i),
        .valid_mask_i(valid_mask_i),
        .msg0_i(msg0_i),
        .msg1_i(msg1_i),
        .msg2_i(msg2_i),
        .msg3_i(msg3_i),
        .msg4_i(msg4_i),

        .ready_o(ready_o),
        .busy_o(busy_o),
        .batch_done_o(batch_done_o),
        .done_mask_o(done_mask_o),
        .digest_valid_mask_o(digest_valid_mask_o),
        .digest0_o(digest0_o),
        .digest1_o(digest1_o),
        .digest2_o(digest2_o),
        .digest3_o(digest3_o),
        .digest4_o(digest4_o),

        .stage_valid_o(stage_valid_o),
        .stage_data_en_o(stage_data_en_o),
        .launch_cycle_o(launch_cycle_o),
        .launch_valid_o(launch_valid_o),
        .launch_ctx_o(launch_ctx_o),
        .launch_round_o(launch_round_o)
    );

endmodule

`default_nettype wire
