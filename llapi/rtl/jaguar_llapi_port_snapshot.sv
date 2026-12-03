// SPDX-License-Identifier: GPL-2.0-or-later
// One port's complete-report validity. No pause, autofire or adapter mode writes.
module jaguar_llapi_port_snapshot #(
    parameter integer PROFILE = 0,
    parameter integer TIMEOUT_CYCLES = 5000000
) (
    input  wire        clk_50m,
    input  wire        reset,
    input  wire        enable,
    input  wire        status_valid,
    input  wire        status_update,
    input  wire        link_fault,
    input  wire [7:0]  raw_type,
    input  wire [31:0] raw_buttons,
    input  wire [7:0]  raw_hat,
    output reg         snapshot_valid,
    output reg         snapshot_update,
    output reg  [31:0] snapshot_joystick
);
    localparam integer AGE_WIDTH = TIMEOUT_CYCLES > 1 ? $clog2(TIMEOUT_CYCLES + 1) : 1;
    reg [AGE_WIDTH-1:0] age;
    wire profile_supported;
    wire [31:0] decoded;

    jaguar_llapi_decode #(.PROFILE(PROFILE)) decode (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .supported(profile_supported), .joystick(decoded)
    );

    always @(posedge clk_50m or posedge reset) begin
        if (reset) begin
            snapshot_valid <= 1'b0;
            snapshot_update <= 1'b0;
            snapshot_joystick <= 32'd0;
            age <= 0;
        end else begin
            snapshot_update <= 1'b0;
            // Invalidity wins even if a complete-report pulse coincides with it.
            if (!enable || link_fault || !status_valid || !profile_supported) begin
                snapshot_update <= snapshot_valid;
                snapshot_valid <= 1'b0;
                snapshot_joystick <= 32'd0;
                age <= 0;
            end else if (status_update) begin
                snapshot_valid <= 1'b1;
                snapshot_update <= 1'b1;
                snapshot_joystick <= decoded;
                age <= 0;
            end else if (snapshot_valid) begin
                if (age >= TIMEOUT_CYCLES - 1) begin
                    snapshot_valid <= 1'b0;
                    snapshot_update <= 1'b1;
                    snapshot_joystick <= 32'd0;
                    age <= age;
                end else age <= age + 1'b1;
            end
        end
    end

`ifndef SYNTHESIS
    initial if (TIMEOUT_CYCLES < 1) $fatal(1, "TIMEOUT_CYCLES must be positive");
`endif
endmodule
