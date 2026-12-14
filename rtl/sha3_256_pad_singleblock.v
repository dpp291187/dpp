`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Optional generic single-rate-block SHA3-256 padding utility.
// Supports message lengths 0..135 bytes (one SHA3-256 rate block after padding).
//
// Packing convention:
//   message byte j is msg_i[8*j +: 8].
//   The first message byte is therefore msg_i[7:0].
//
// This module is synthesizable, but the main ASIC comparison top uses the much
// smaller fixed-64-bit wrapper to preserve comparability with the conference
// prototype. Use this utility for functional boundary tests or a future wrapper.
// -----------------------------------------------------------------------------
module sha3_256_pad_singleblock(
    input  wire [1079:0] msg_i,
    input  wire [7:0]    msg_len_bytes_i,
    output reg  [1599:0] state_o,
    output reg           valid_o
);
    integer j;

    always @* begin
        state_o = 1600'b0;
        valid_o = 1'b0;

        if (msg_len_bytes_i <= 8'd135) begin
            valid_o = 1'b1;
            for (j = 0; j < 135; j = j + 1) begin
                if (j < msg_len_bytes_i)
                    state_o[j*8 +: 8] = msg_i[j*8 +: 8];
            end

            // SHA-3 domain separation suffix (0x06) starts immediately after M.
            state_o[msg_len_bytes_i*8 +: 8] = 8'h06;
            // Final '1' of pad10*1 at the end of the 1088-bit rate block.
            state_o[1087] = 1'b1;
        end
    end
endmodule

`default_nettype wire
