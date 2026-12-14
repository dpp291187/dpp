`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Keccak-f[1600] pipeline stage S4
// Computes the next G2 chi lanes. R4 retains B and all G1+G2 partial outputs.
// -----------------------------------------------------------------------------
module keccak_stage4_chi_g2 #(
    parameter integer G1 = 9,
    parameter integer G2 = 8,
    parameter integer ACTIVITY_CTRL = 1
)(
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         run_i,
    input  wire                         valid_i,
    input  wire [2:0]                   ctx_i,
    input  wire [4:0]                   round_i,
    input  wire [1599:0]                b_i,
    input  wire [64*G1-1:0]             z1_i,

    output reg                          valid_o,
    output reg  [2:0]                   ctx_o,
    output reg  [4:0]                   round_o,
    output reg  [1599:0]                b_o,
    output reg  [64*(G1+G2)-1:0]        z12_o,
    output wire                         data_en_o
);

    reg [64*(G1+G2)-1:0] z12_comb;
    integer k;
    integer y;
    integer x;

    function [63:0] get_lane;
        input [1599:0] s;
        input integer idx;
        begin
            get_lane = s[idx*64 +: 64];
        end
    endfunction

    assign data_en_o = run_i & ((ACTIVITY_CTRL != 0) ? valid_i : 1'b1);

    always @* begin
        z12_comb = {(G1+G2){64'b0}};
        z12_comb[64*G1-1:0] = z1_i;

        for (k = G1; k < (G1+G2); k = k + 1) begin
            y = k / 5;
            x = k % 5;
            z12_comb[k*64 +: 64] =
                get_lane(b_i, y*5+x) ^
                ((~get_lane(b_i, y*5+((x+1)%5))) &
                   get_lane(b_i, y*5+((x+2)%5)));
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_o <= 1'b0;
            ctx_o   <= 3'b000;
            round_o <= 5'b00000;
            b_o     <= 1600'b0;
            z12_o   <= {(G1+G2){64'b0}};
        end else if (run_i) begin
            valid_o <= valid_i;
            if ((ACTIVITY_CTRL == 0) || valid_i) begin
                ctx_o   <= ctx_i;
                round_o <= round_i;
                b_o     <= b_i;
                z12_o   <= z12_comb;
            end
        end
    end

endmodule

`default_nettype wire
