`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Generic 32-bit memory-mapped register wrapper for the five-context SHA3 core.
// This is NOT a TileLink protocol adapter. In Rocket Chip/Chipyard, map these
// registers through the existing TileLink RegisterRouter/adapter at base
// 0x10005000. For ASIC standalone testing it provides a simple one-cycle bus.
//
// Relative word address map (byte offsets from the peripheral base):
//   0x00 CONTROL: W bit0=START pulse; R=0
//   0x04 STATUS : bit0 READY, bit1 BUSY, bit2 DONE_STICKY,
//                 bits[12:8] DIGEST_VALID_MASK, bits[20:16] DONE_MASK
//   0x08 VALID_MASK: bits[4:0]
//   0x0C LAST_BUSY_CYCLES: exact accelerator busy-clock count of last batch
//   0x10/14 MSG0 low/high 32 bits
//   0x18/1C MSG1 low/high
//   0x20/24 MSG2 low/high
//   0x28/2C MSG3 low/high
//   0x30/34 MSG4 low/high
//   0x40..0x5C DIGEST0 word0..7, word0 = digest[255:224]
//   0x60..0x7C DIGEST1
//   0x80..0x9C DIGEST2
//   0xA0..0xBC DIGEST3
//   0xC0..0xDC DIGEST4
//
// Bus contract:
//   bus_valid_i asserted for a request; bus_ready_o is combinational 1 for valid
//   accesses. Writes commit on the rising edge. Reads are combinational.
// -----------------------------------------------------------------------------
module keccak_mmio_regs #(
    parameter integer G1 = 9,
    parameter integer G2 = 8,
    parameter integer G3 = 8,
    parameter integer ACTIVITY_CTRL = 1
)(
    input  wire          clk,
    input  wire          rst_n,
    input  wire          bus_valid_i,
    input  wire          bus_write_i,
    input  wire [7:0]    bus_addr_i,
    input  wire [31:0]   bus_wdata_i,
    input  wire [3:0]    bus_wstrb_i,
    output wire          bus_ready_o,
    output reg  [31:0]   bus_rdata_o,
    output wire          bus_error_o,

    output wire [4:0]    stage_valid_o,
    output wire [4:0]    stage_data_en_o
);

    reg [4:0]  valid_mask_q;
    reg [63:0] msg0_q, msg1_q, msg2_q, msg3_q, msg4_q;
    reg        start_pulse;
    reg        done_sticky;
    reg [31:0] busy_cycles_q;
    reg [31:0] last_busy_cycles_q;

    wire ready, busy, batch_done;
    wire [4:0] done_mask;
    wire [4:0] digest_valid_mask;
    wire [255:0] d0, d1, d2, d3, d4;
    wire launch_cycle, launch_valid;
    wire [2:0] launch_ctx;
    wire [4:0] launch_round;

    function [31:0] apply_wstrb;
        input [31:0] oldv;
        input [31:0] newv;
        input [3:0]  strb;
        reg [31:0] t;
        begin
            t = oldv;
            if (strb[0]) t[7:0]   = newv[7:0];
            if (strb[1]) t[15:8]  = newv[15:8];
            if (strb[2]) t[23:16] = newv[23:16];
            if (strb[3]) t[31:24] = newv[31:24];
            apply_wstrb = t;
        end
    endfunction

    assign bus_ready_o = bus_valid_i;
    assign bus_error_o = 1'b0;

    sha3_256_5ctx_top #(
        .G1(G1), .G2(G2), .G3(G3), .ACTIVITY_CTRL(ACTIVITY_CTRL)
    ) u_accel (
        .clk(clk), .rst_n(rst_n), .start_i(start_pulse), .valid_mask_i(valid_mask_q),
        .msg0_i(msg0_q), .msg1_i(msg1_q), .msg2_i(msg2_q), .msg3_i(msg3_q), .msg4_i(msg4_q),
        .ready_o(ready), .busy_o(busy), .batch_done_o(batch_done), .done_mask_o(done_mask),
        .digest_valid_mask_o(digest_valid_mask),
        .digest0_o(d0), .digest1_o(d1), .digest2_o(d2), .digest3_o(d3), .digest4_o(d4),
        .stage_valid_o(stage_valid_o), .stage_data_en_o(stage_data_en_o),
        .launch_cycle_o(launch_cycle), .launch_valid_o(launch_valid),
        .launch_ctx_o(launch_ctx), .launch_round_o(launch_round)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_mask_q <= 5'b00001;
            msg0_q <= 64'b0; msg1_q <= 64'b0; msg2_q <= 64'b0;
            msg3_q <= 64'b0; msg4_q <= 64'b0;
            start_pulse <= 1'b0;
            done_sticky <= 1'b0;
            busy_cycles_q <= 32'b0;
            last_busy_cycles_q <= 32'b0;
        end else begin
            start_pulse <= 1'b0;
            if (start_pulse)
                busy_cycles_q <= 32'b0;
            else if (busy)
                busy_cycles_q <= busy_cycles_q + 32'd1;

            if (batch_done) begin
                done_sticky <= 1'b1;
                last_busy_cycles_q <= busy_cycles_q;
            end

            if (bus_valid_i && bus_write_i) begin
                case (bus_addr_i)
                    8'h00: begin
                        if (bus_wstrb_i[0] && bus_wdata_i[0] && ready) begin
                            start_pulse <= 1'b1;
                            done_sticky <= 1'b0;
                        end
                    end
                    8'h08: begin
                        if (bus_wstrb_i[0]) valid_mask_q <= bus_wdata_i[4:0];
                    end
                    8'h10: msg0_q[31:0]  <= apply_wstrb(msg0_q[31:0],  bus_wdata_i, bus_wstrb_i);
                    8'h14: msg0_q[63:32] <= apply_wstrb(msg0_q[63:32], bus_wdata_i, bus_wstrb_i);
                    8'h18: msg1_q[31:0]  <= apply_wstrb(msg1_q[31:0],  bus_wdata_i, bus_wstrb_i);
                    8'h1C: msg1_q[63:32] <= apply_wstrb(msg1_q[63:32], bus_wdata_i, bus_wstrb_i);
                    8'h20: msg2_q[31:0]  <= apply_wstrb(msg2_q[31:0],  bus_wdata_i, bus_wstrb_i);
                    8'h24: msg2_q[63:32] <= apply_wstrb(msg2_q[63:32], bus_wdata_i, bus_wstrb_i);
                    8'h28: msg3_q[31:0]  <= apply_wstrb(msg3_q[31:0],  bus_wdata_i, bus_wstrb_i);
                    8'h2C: msg3_q[63:32] <= apply_wstrb(msg3_q[63:32], bus_wdata_i, bus_wstrb_i);
                    8'h30: msg4_q[31:0]  <= apply_wstrb(msg4_q[31:0],  bus_wdata_i, bus_wstrb_i);
                    8'h34: msg4_q[63:32] <= apply_wstrb(msg4_q[63:32], bus_wdata_i, bus_wstrb_i);
                    default: begin end
                endcase
            end
        end
    end

    always @* begin
        bus_rdata_o = 32'b0;
        case (bus_addr_i)
            8'h00: bus_rdata_o = 32'b0;
            8'h04: begin
                bus_rdata_o = 32'b0;
                bus_rdata_o[0] = ready;
                bus_rdata_o[1] = busy;
                bus_rdata_o[2] = done_sticky;
                bus_rdata_o[12:8]  = digest_valid_mask;
                bus_rdata_o[20:16] = done_mask;
            end
            8'h08: bus_rdata_o = {27'b0, valid_mask_q};
            8'h0C: bus_rdata_o = last_busy_cycles_q;
            8'h10: bus_rdata_o = msg0_q[31:0];
            8'h14: bus_rdata_o = msg0_q[63:32];
            8'h18: bus_rdata_o = msg1_q[31:0];
            8'h1C: bus_rdata_o = msg1_q[63:32];
            8'h20: bus_rdata_o = msg2_q[31:0];
            8'h24: bus_rdata_o = msg2_q[63:32];
            8'h28: bus_rdata_o = msg3_q[31:0];
            8'h2C: bus_rdata_o = msg3_q[63:32];
            8'h30: bus_rdata_o = msg4_q[31:0];
            8'h34: bus_rdata_o = msg4_q[63:32];

            8'h40: bus_rdata_o = d0[255:224]; 8'h44: bus_rdata_o = d0[223:192];
            8'h48: bus_rdata_o = d0[191:160]; 8'h4C: bus_rdata_o = d0[159:128];
            8'h50: bus_rdata_o = d0[127:96];  8'h54: bus_rdata_o = d0[95:64];
            8'h58: bus_rdata_o = d0[63:32];   8'h5C: bus_rdata_o = d0[31:0];

            8'h60: bus_rdata_o = d1[255:224]; 8'h64: bus_rdata_o = d1[223:192];
            8'h68: bus_rdata_o = d1[191:160]; 8'h6C: bus_rdata_o = d1[159:128];
            8'h70: bus_rdata_o = d1[127:96];  8'h74: bus_rdata_o = d1[95:64];
            8'h78: bus_rdata_o = d1[63:32];   8'h7C: bus_rdata_o = d1[31:0];

            8'h80: bus_rdata_o = d2[255:224]; 8'h84: bus_rdata_o = d2[223:192];
            8'h88: bus_rdata_o = d2[191:160]; 8'h8C: bus_rdata_o = d2[159:128];
            8'h90: bus_rdata_o = d2[127:96];  8'h94: bus_rdata_o = d2[95:64];
            8'h98: bus_rdata_o = d2[63:32];   8'h9C: bus_rdata_o = d2[31:0];

            8'hA0: bus_rdata_o = d3[255:224]; 8'hA4: bus_rdata_o = d3[223:192];
            8'hA8: bus_rdata_o = d3[191:160]; 8'hAC: bus_rdata_o = d3[159:128];
            8'hB0: bus_rdata_o = d3[127:96];  8'hB4: bus_rdata_o = d3[95:64];
            8'hB8: bus_rdata_o = d3[63:32];   8'hBC: bus_rdata_o = d3[31:0];

            8'hC0: bus_rdata_o = d4[255:224]; 8'hC4: bus_rdata_o = d4[223:192];
            8'hC8: bus_rdata_o = d4[191:160]; 8'hCC: bus_rdata_o = d4[159:128];
            8'hD0: bus_rdata_o = d4[127:96];  8'hD4: bus_rdata_o = d4[95:64];
            8'hD8: bus_rdata_o = d4[63:32];   8'hDC: bus_rdata_o = d4[31:0];
            default: bus_rdata_o = 32'b0;
        endcase
    end

endmodule

`default_nettype wire
