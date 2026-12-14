`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Keccak-f[1600] pipeline stage S2
//   - Completes theta: A_theta[y,x] = A[y,x] XOR D[x]
//   - Applies rho fixed rotations and pi fixed lane permutation.
//   - Registers the complete pre-chi state B.
// -----------------------------------------------------------------------------
module keccak_stage2_theta_rhopi #(
    parameter integer ACTIVITY_CTRL = 1
)(
    input  wire          clk,
    input  wire          rst_n,
    input  wire          run_i,
    input  wire          valid_i,
    input  wire [2:0]    ctx_i,
    input  wire [4:0]    round_i,
    input  wire [1599:0] state_i,
    input  wire [319:0]  d_i,

    output reg           valid_o,
    output reg  [2:0]    ctx_o,
    output reg  [4:0]    round_o,
    output reg  [1599:0] b_o,
    output wire          data_en_o
);

    reg [1599:0] theta_state;
    reg [1599:0] b_comb;
    integer y;
    integer x;
    integer sy;
    integer sx;

    function [63:0] get_lane;
        input [1599:0] s;
        input integer idx;
        begin
            get_lane = s[idx*64 +: 64];
        end
    endfunction

    function integer rho_offset;
        input integer yy;
        input integer xx;
        integer idx;
        begin
            idx = yy*5 + xx;
            case (idx)
                 0: rho_offset =  0;
                 1: rho_offset =  1;
                 2: rho_offset = 62;
                 3: rho_offset = 28;
                 4: rho_offset = 27;
                 5: rho_offset = 36;
                 6: rho_offset = 44;
                 7: rho_offset =  6;
                 8: rho_offset = 55;
                 9: rho_offset = 20;
                10: rho_offset =  3;
                11: rho_offset = 10;
                12: rho_offset = 43;
                13: rho_offset = 25;
                14: rho_offset = 39;
                15: rho_offset = 41;
                16: rho_offset = 45;
                17: rho_offset = 15;
                18: rho_offset = 21;
                19: rho_offset =  8;
                20: rho_offset = 18;
                21: rho_offset =  2;
                22: rho_offset = 61;
                23: rho_offset = 56;
                24: rho_offset = 14;
                default: rho_offset = 0;
            endcase
        end
    endfunction

    function [63:0] rotl64;
        input [63:0] v;
        input integer sh;
        begin
            if (sh == 0)
                rotl64 = v;
            else
                rotl64 = (v << sh) | (v >> (64-sh));
        end
    endfunction

    assign data_en_o = run_i & ((ACTIVITY_CTRL != 0) ? valid_i : 1'b1);

    always @* begin
        theta_state = 1600'b0;
        b_comb      = 1600'b0;

        for (y = 0; y < 5; y = y + 1) begin
            for (x = 0; x < 5; x = x + 1) begin
                theta_state[(y*5+x)*64 +: 64] =
                    get_lane(state_i, y*5+x) ^ d_i[x*64 +: 64];
            end
        end

        // Matches the mapping used by the validated VHDL prototype:
        // B[y_out,x_out] = ROT(A_theta[x_out, (x_out+3*y_out) mod 5], r[...]).
        for (y = 0; y < 5; y = y + 1) begin
            for (x = 0; x < 5; x = x + 1) begin
                sy = x;
                sx = (x + 3*y) % 5;
                b_comb[(y*5+x)*64 +: 64] =
                    rotl64(get_lane(theta_state, sy*5+sx), rho_offset(sy,sx));
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_o <= 1'b0;
            ctx_o   <= 3'b000;
            round_o <= 5'b00000;
            b_o     <= 1600'b0;
        end else if (run_i) begin
            valid_o <= valid_i;
            if ((ACTIVITY_CTRL == 0) || valid_i) begin
                ctx_o   <= ctx_i;
                round_o <= round_i;
                b_o     <= b_comb;
            end
        end
    end

endmodule

`default_nettype wire
