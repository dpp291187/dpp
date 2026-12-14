`timescale 1ns/1ps
`default_nettype none

// SHA3-256 digest extraction from the first 256 state bits after Keccak-f[1600].
// Output byte order matches conventional hexadecimal SHA3-256 notation and the
// validated conference-terminal results.
module sha3_256_digest(
    input  wire [1599:0] state_i,
    output wire [255:0]  digest_o
);
    function [63:0] bswap64;
        input [63:0] x;
        begin
            bswap64 = {x[7:0], x[15:8], x[23:16], x[31:24],
                       x[39:32], x[47:40], x[55:48], x[63:56]};
        end
    endfunction

    assign digest_o = { bswap64(state_i[63:0]),
                        bswap64(state_i[127:64]),
                        bswap64(state_i[191:128]),
                        bswap64(state_i[255:192]) };
endmodule

`default_nettype wire
