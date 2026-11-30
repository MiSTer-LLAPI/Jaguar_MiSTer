// SPDX-License-Identifier: GPL-2.0-or-later
// Preparatory USER_IO selector. Not wired into the upstream core yet.
// requested_mode must already be coherent in clk_50m; do not cross raw OSD bits.
// A logical 1 releases a pin through MiSTer's existing open-drain sys_top.
// 0: original JagLink; 1: LLAPI; 2: SNAC reader; 3: all released.
// Every owner change includes a complete clock period with all pins released.
module jaguar_user_port_owner (
    input  wire       clk_50m,
    input  wire       reset,
    input  wire [1:0] requested_mode,
    input  wire [6:0] user_in,
    input  wire       jaglink_tx,
    input  wire [6:0] llapi_out,
    input  wire [6:0] snac_out,
    output reg  [6:0] user_out,
    output wire       jaglink_rx,
    output wire [6:0] llapi_in,
    output wire [6:0] snac_in,
    output wire       jaglink_enable,
    output wire       llapi_enable,
    output wire       snac_enable,
    output wire [1:0] active_owner
);
    localparam [1:0] JAGLINK = 2'd0, LLAPI = 2'd1, SNAC = 2'd2, IDLE = 2'd3;
    reg [1:0] owner = IDLE;
    always @(posedge clk_50m) begin
        if (reset) owner <= IDLE;
        else if (owner != requested_mode) begin
            if (owner == IDLE) owner <= requested_mode;
            else owner <= IDLE;
        end
    end
    assign active_owner = reset ? IDLE : owner;
    assign jaglink_enable = !reset && owner == JAGLINK;
    assign llapi_enable = !reset && owner == LLAPI;
    assign snac_enable = !reset && owner == SNAC;
    assign jaglink_rx = jaglink_enable ? user_in[2] : 1'b1;
    assign llapi_in = llapi_enable ? user_in : 7'h7f;
    assign snac_in = snac_enable ? user_in : 7'h7f;
    always_comb begin
        user_out = 7'h7f;
        if (!reset) begin
            case (owner)
                JAGLINK: user_out[1] = jaglink_tx;
                LLAPI: user_out = llapi_out;
                SNAC: user_out = snac_out;
                default: user_out = 7'h7f;
            endcase
        end
    end
endmodule
