`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// SHA3-256 padding for exactly one 64-bit (8-byte) message.
// msg_i is written in normal hexadecimal byte order, e.g. 64'h8bca931c8a132d2f
// represents bytes 8b ca 93 1c 8a 13 2d 2f.
//
// Keccak rate for SHA3-256 is 1088 bits = 136 bytes.
// Domain suffix is 0x06 and pad10*1 sets the MSB of rate byte 135.
// This corrects the old prototype PADDING.vhd, which set only bit 64.
// -----------------------------------------------------------------------------
module sha3_256_pad64(
    input  wire [63:0]   msg_i,
    output reg  [1599:0] state_o
);

    function [63:0] bswap64;
        input [63:0] x;
        begin
            bswap64 = {x[7:0], x[15:8], x[23:16], x[31:24],
                       x[39:32], x[47:40], x[55:48], x[63:56]};
        end
    endfunction

    always @* begin
        state_o = 1600'b0;
        state_o[63:0]  = bswap64(msg_i);
        state_o[71:64] = 8'h06;
        state_o[1087]  = 1'b1;
    end

endmodule

`default_nettype wire
