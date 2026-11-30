// SPDX-License-Identifier: GPL-2.0-or-later
// Bundled-data request/acknowledge mailbox. The source holding register cannot
// change until the destination has captured it and its ACK has returned.
// Both resets must originate from the same asynchronously asserted reset, with
// independent synchronous release. The data path needs physical CDC/STA review;
// async_reg attributes alone do not establish a bundled-data timing bound.
module jaguar_llapi_snapshot_cdc (
    input  wire        src_clk,
    input  wire        src_reset,
    input  wire        src_valid,
    input  wire        src_update,
    input  wire [31:0] src_joystick,
    input  wire        dst_clk,
    input  wire        dst_reset,
    output reg         dst_valid,
    output reg         dst_update,
    output reg  [31:0] dst_joystick
);
    reg [32:0] holding;
    reg request;
    reg acknowledge;
    (* async_reg = "true" *) reg ack_meta, ack_sync;
    (* async_reg = "true" *) reg request_meta, request_sync;
    reg previous_valid;
    reg invalid_pending;
    reg data_pending;
    reg [31:0] latest_joystick;
    wire invalidate_now = previous_valid && !src_valid;
    wire data_now = src_valid && (src_update || !previous_valid);

    always @(posedge src_clk or posedge src_reset) begin
        if (src_reset) begin
            holding <= 33'd0;
            request <= 1'b0;
            ack_meta <= 1'b0;
            ack_sync <= 1'b0;
            previous_valid <= 1'b0;
            invalid_pending <= 1'b0;
            data_pending <= 1'b0;
            latest_joystick <= 32'd0;
        end else begin
            ack_meta <= acknowledge;
            ack_sync <= ack_meta;
            previous_valid <= src_valid;
            if (data_now) begin
                latest_joystick <= src_joystick;
                data_pending <= 1'b1;
            end
            if (!src_valid) data_pending <= 1'b0;
            if (invalidate_now) invalid_pending <= 1'b1;

            if (request == ack_sync) begin
                // Preserve the invalidation barrier through rapid reconnection.
                // New valid data waits until the invalid sample is acknowledged.
                if (invalid_pending || invalidate_now) begin
                    holding <= 33'd0;
                    request <= ~request;
                    invalid_pending <= 1'b0;
                end else if (src_valid && (data_pending || data_now)) begin
                    holding <= {1'b1, data_now ? src_joystick : latest_joystick};
                    request <= ~request;
                    data_pending <= 1'b0;
                end
            end
        end
    end

    always @(posedge dst_clk or posedge dst_reset) begin
        if (dst_reset) begin
            request_meta <= 1'b0;
            request_sync <= 1'b0;
            acknowledge <= 1'b0;
            dst_valid <= 1'b0;
            dst_update <= 1'b0;
            dst_joystick <= 32'd0;
        end else begin
            request_meta <= request;
            request_sync <= request_meta;
            dst_update <= 1'b0;
            if (request_sync != acknowledge) begin
                dst_valid <= holding[32];
                dst_joystick <= holding[31:0];
                dst_update <= 1'b1;
                acknowledge <= request_sync;
            end
        end
    end
endmodule
