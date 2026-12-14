`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Keccak-f[1600] pipeline stage S1
//   - Computes C[x] and D[x] for theta.
//   - Registers the unchanged 1600-bit input state and the five 64-bit D lanes.
//
// State packing follows the original VHDL used in the conference prototype:
//   lane(y,x) = state[(y*5+x)*64 +: 64], with y,x in {0,...,4}.
// Thus lane 0 (y=0,x=0) occupies state[63:0].
//
// ACTIVITY_CTRL = 1: data/metadata registers update only for valid tokens.
// ACTIVITY_CTRL = 0: data/metadata registers update every run cycle.
// Valid propagation is identical in both modes.
// -----------------------------------------------------------------------------
module keccak_stage1_theta #(
    parameter integer ACTIVITY_CTRL = 1
)(
    input  wire          clk,
    input  wire          rst_n,
    input  wire          run_i,
    input  wire          valid_i,
    input  wire [2:0]    ctx_i,
    input  wire [4:0]    round_i,
    input  wire [1599:0] state_i,

    output reg           valid_o,
    output reg  [2:0]    ctx_o,
    output reg  [4:0]    round_o,
    output reg  [1599:0] state_o,
    output reg  [319:0]  d_o,
    output wire          data_en_o
);

    reg [63:0] c [0:4];
    reg [63:0] d [0:4];
    reg [319:0] d_comb;
    integer x;
    integer y;

    function [63:0] get_lane;
        input [1599:0] s;
        input integer idx;
        begin
            get_lane = s[idx*64 +: 64];
        end
    endfunction

    assign data_en_o = run_i & ((ACTIVITY_CTRL != 0) ? valid_i : 1'b1);

    always @* begin
        for (x = 0; x < 5; x = x + 1) begin
            c[x] = 64'b0;
            for (y = 0; y < 5; y = y + 1) begin
                c[x] = c[x] ^ get_lane(state_i, y*5 + x);
            end
        end

        for (x = 0; x < 5; x = x + 1) begin
            // D[x] = C[x-1] XOR ROTL1(C[x+1])
            d[x] = c[(x+4)%5] ^ {c[(x+1)%5][62:0], c[(x+1)%5][63]};
            d_comb[x*64 +: 64] = d[x];
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_o <= 1'b0;
            ctx_o   <= 3'b000;
            round_o <= 5'b00000;
            state_o <= 1600'b0;
            d_o     <= 320'b0;
        end else if (run_i) begin
            // Bubble/valid propagation must happen even when data is held.
            valid_o <= valid_i;

            if ((ACTIVITY_CTRL == 0) || valid_i) begin
                ctx_o   <= ctx_i;
                round_o <= round_i;
                state_o <= state_i;
                d_o     <= d_comb;
            end
        end
    end

endmodule

`default_nettype wire
