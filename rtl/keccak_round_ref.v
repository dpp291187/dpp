`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Monolithic combinational Keccak-f[1600] round reference.
// Intended for verification of the five-stage partitioned implementation.
// It is synthesizable but is NOT used by the journal synthesis tops.
// -----------------------------------------------------------------------------
module keccak_round_ref(
    input  wire [1599:0] state_i,
    input  wire [4:0]    round_i,
    output reg  [1599:0] state_o
);
    reg [63:0] c[0:4];
    reg [63:0] d[0:4];
    reg [1599:0] theta_state;
    reg [1599:0] b;
    reg [1599:0] z;
    integer x,y,sy,sx,k;

    function [63:0] get_lane;
        input [1599:0] s;
        input integer idx;
        begin get_lane = s[idx*64 +:64]; end
    endfunction

    function integer rho_offset;
        input integer yy;
        input integer xx;
        integer idx;
        begin
            idx=yy*5+xx;
            case(idx)
                 0:rho_offset=0;   1:rho_offset=1;  2:rho_offset=62; 3:rho_offset=28; 4:rho_offset=27;
                 5:rho_offset=36;  6:rho_offset=44; 7:rho_offset=6;  8:rho_offset=55; 9:rho_offset=20;
                10:rho_offset=3;  11:rho_offset=10;12:rho_offset=43;13:rho_offset=25;14:rho_offset=39;
                15:rho_offset=41;16:rho_offset=45;17:rho_offset=15;18:rho_offset=21;19:rho_offset=8;
                20:rho_offset=18;21:rho_offset=2; 22:rho_offset=61;23:rho_offset=56;24:rho_offset=14;
                default:rho_offset=0;
            endcase
        end
    endfunction

    function [63:0] rotl64;
        input [63:0] v;
        input integer sh;
        begin
            if(sh==0) rotl64=v;
            else rotl64=(v<<sh)|(v>>(64-sh));
        end
    endfunction

    function [63:0] rc;
        input [4:0] r;
        begin
            case(r)
                 0:rc=64'h0000000000000001;  1:rc=64'h0000000000008082;
                 2:rc=64'h800000000000808A;  3:rc=64'h8000000080008000;
                 4:rc=64'h000000000000808B;  5:rc=64'h0000000080000001;
                 6:rc=64'h8000000080008081;  7:rc=64'h8000000000008009;
                 8:rc=64'h000000000000008A;  9:rc=64'h0000000000000088;
                10:rc=64'h0000000080008009; 11:rc=64'h000000008000000A;
                12:rc=64'h000000008000808B; 13:rc=64'h800000000000008B;
                14:rc=64'h8000000000008089; 15:rc=64'h8000000000008003;
                16:rc=64'h8000000000008002; 17:rc=64'h8000000000000080;
                18:rc=64'h000000000000800A; 19:rc=64'h800000008000000A;
                20:rc=64'h8000000080008081; 21:rc=64'h8000000000008080;
                22:rc=64'h0000000080000001; 23:rc=64'h8000000080008008;
                default:rc=64'b0;
            endcase
        end
    endfunction

    always @* begin
        theta_state=1600'b0; b=1600'b0; z=1600'b0; state_o=1600'b0;
        for(x=0;x<5;x=x+1) begin
            c[x]=64'b0;
            for(y=0;y<5;y=y+1) c[x]=c[x]^get_lane(state_i,y*5+x);
        end
        for(x=0;x<5;x=x+1) d[x]=c[(x+4)%5]^{c[(x+1)%5][62:0],c[(x+1)%5][63]};
        for(y=0;y<5;y=y+1)
            for(x=0;x<5;x=x+1)
                theta_state[(y*5+x)*64 +:64]=get_lane(state_i,y*5+x)^d[x];
        for(y=0;y<5;y=y+1) begin
            for(x=0;x<5;x=x+1) begin
                sy=x; sx=(x+3*y)%5;
                b[(y*5+x)*64 +:64]=rotl64(get_lane(theta_state,sy*5+sx),rho_offset(sy,sx));
            end
        end
        for(k=0;k<25;k=k+1) begin
            y=k/5; x=k%5;
            z[k*64 +:64]=get_lane(b,k)^((~get_lane(b,y*5+((x+1)%5)))&get_lane(b,y*5+((x+2)%5)));
        end
        state_o=z;
        state_o[63:0]=z[63:0]^rc(round_i);
    end
endmodule

`default_nettype wire
