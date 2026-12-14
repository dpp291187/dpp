`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Keccak-f[1600] pipeline stage S5
//   - Completes the remaining G3 chi lanes from the unchanged pre-chi state B.
//   - Reconstructs all 25 chi output lanes.
//   - Applies iota to lane (y=0,x=0) using the token's round identifier.
// -----------------------------------------------------------------------------
module keccak_stage5_chi_g3_iota #(
    parameter integer G1 = 9,
    parameter integer G2 = 8,
    parameter integer G3 = 8,
    parameter integer ACTIVITY_CTRL = 1
)(
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         run_i,
    input  wire                         valid_i,
    input  wire [2:0]                   ctx_i,
    input  wire [4:0]                   round_i,
    input  wire [1599:0]                b_i,
    input  wire [64*(G1+G2)-1:0]        z12_i,

    output reg                          valid_o,
    output reg  [2:0]                   ctx_o,
    output reg  [4:0]                   round_o,
    output reg  [1599:0]                state_o,
    output wire                         data_en_o
);

    reg [1599:0] z_full;
    reg [1599:0] state_comb;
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

    function [63:0] round_constant;
        input [4:0] r;
        begin
            case (r)
                 5'd0:  round_constant = 64'h0000000000000001;
                 5'd1:  round_constant = 64'h0000000000008082;
                 5'd2:  round_constant = 64'h800000000000808A;
                 5'd3:  round_constant = 64'h8000000080008000;
                 5'd4:  round_constant = 64'h000000000000808B;
                 5'd5:  round_constant = 64'h0000000080000001;
                 5'd6:  round_constant = 64'h8000000080008081;
                 5'd7:  round_constant = 64'h8000000000008009;
                 5'd8:  round_constant = 64'h000000000000008A;
                 5'd9:  round_constant = 64'h0000000000000088;
                 5'd10: round_constant = 64'h0000000080008009;
                 5'd11: round_constant = 64'h000000008000000A;
                 5'd12: round_constant = 64'h000000008000808B;
                 5'd13: round_constant = 64'h800000000000008B;
                 5'd14: round_constant = 64'h8000000000008089;
                 5'd15: round_constant = 64'h8000000000008003;
                 5'd16: round_constant = 64'h8000000000008002;
                 5'd17: round_constant = 64'h8000000000000080;
                 5'd18: round_constant = 64'h000000000000800A;
                 5'd19: round_constant = 64'h800000008000000A;
                 5'd20: round_constant = 64'h8000000080008081;
                 5'd21: round_constant = 64'h8000000000008080;
                 5'd22: round_constant = 64'h0000000080000001;
                 5'd23: round_constant = 64'h8000000080008008;
                 default: round_constant = 64'h0000000000000000;
            endcase
        end
    endfunction

    assign data_en_o = run_i & ((ACTIVITY_CTRL != 0) ? valid_i : 1'b1);

    always @* begin
        z_full    = 1600'b0;
        state_comb = 1600'b0;

        // Previously computed chi lanes.
        for (k = 0; k < (G1+G2); k = k + 1) begin
            z_full[k*64 +: 64] = z12_i[k*64 +: 64];
        end

        // Final group. All operands still come from unchanged B.
        for (k = (G1+G2); k < (G1+G2+G3); k = k + 1) begin
            y = k / 5;
            x = k % 5;
            z_full[k*64 +: 64] =
                get_lane(b_i, y*5+x) ^
                ((~get_lane(b_i, y*5+((x+1)%5))) &
                   get_lane(b_i, y*5+((x+2)%5)));
        end

        state_comb = z_full;
        state_comb[63:0] = z_full[63:0] ^ round_constant(round_i);
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_o <= 1'b0;
            ctx_o   <= 3'b000;
            round_o <= 5'b00000;
            state_o <= 1600'b0;
        end else if (run_i) begin
            valid_o <= valid_i;
            if ((ACTIVITY_CTRL == 0) || valid_i) begin
                ctx_o   <= ctx_i;
                round_o <= round_i;
                state_o <= state_comb;
            end
        end
    end

endmodule

`default_nettype wire
