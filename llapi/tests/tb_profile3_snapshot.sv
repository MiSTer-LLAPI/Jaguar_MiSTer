// SPDX-License-Identifier: GPL-2.0-or-later
// Synthetic report -> decoder -> coherent snapshot -> unchanged mailbox ->
// USB composition and Numstick priority. No physical-controller claim.
`timescale 1ps/1ps
module tb_profile3_snapshot #(
    parameter integer DST_HALF_PS = 4701
);
    reg src_clk = 0, dst_clk = 0, reset = 1;
    always #10000 src_clk = ~src_clk;
    always #(DST_HALF_PS) dst_clk = ~dst_clk;
    reg enable = 0, status_valid = 0, status_update = 0, link_fault = 0;
    reg [7:0] raw_type = 0, raw_hat = 8, raw_axis_x = 128, raw_axis_y = 128;
    reg [31:0] raw_buttons = 0;
    reg [31:0] usb_word = 32'ha5e001ff;
    wire snapshot_valid, snapshot_update, received_valid, received_update;
    wire [31:0] snapshot, received, joystick;
    wire claimed, keypad_claimed, numstick_enabled;
    integer checks = 0, delivered = 0;

    jaguar_llapi_port_snapshot #(.PROFILE(3), .TIMEOUT_CYCLES(32)) source (
        .clk_50m(src_clk), .reset(reset), .enable(enable),
        .status_valid(status_valid), .status_update(status_update), .link_fault(link_fault),
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .raw_axis_x(raw_axis_x), .raw_axis_y(raw_axis_y),
        .snapshot_valid(snapshot_valid), .snapshot_update(snapshot_update),
        .snapshot_joystick(snapshot));
    jaguar_llapi_snapshot_cdc transfer (
        .src_clk(src_clk), .src_reset(reset), .src_valid(snapshot_valid),
        .src_update(snapshot_update), .src_joystick(snapshot),
        .dst_clk(dst_clk), .dst_reset(reset), .dst_valid(received_valid),
        .dst_update(received_update), .dst_joystick(received));
    jaguar_llapi_input_compose #(.PROFILE(3)) compose (
        .source_valid(received_valid), .snapshot(received), .usb_joystick(usb_word),
        .external_valid(claimed), .keypad_valid(keypad_claimed), .joystick(joystick));
    jaguar_llapi_numstick_policy #(.PROFILE(3)) policy (
        .requested(1'b1), .swap_p1p2(1'b0), .keypad_valid({1'b0, keypad_claimed}),
        .enabled(numstick_enabled));

    always @(negedge dst_clk) begin
        if (received_update && !reset) delivered = delivered + 1;
        if (received_valid && received[31:24] !== 0)
            $fatal(1, "reserved metadata bits crossed as dynamic payload");
        if (claimed && joystick[31:21] !== 0)
            $fatal(1, "ownership metadata leaked to the Jaguar joystick word");
    end

    task send_report(input [7:0] controller, input [31:0] buttons,
                     input [7:0] hat, input [7:0] x, input [7:0] y,
                     input [31:0] expected_bundle, input [31:0] expected_joystick);
        integer before_delivery, attempts;
        begin
            before_delivery = delivered;
            @(negedge src_clk);
            raw_type = controller; raw_buttons = buttons; raw_hat = hat;
            raw_axis_x = x; raw_axis_y = y; status_update = 1;
            @(posedge src_clk); #1;
            if (!snapshot_valid || !snapshot_update || snapshot !== expected_bundle)
                $fatal(1, "snapshot type=%h valid=%b payload=%h/%h",
                    controller, snapshot_valid, snapshot, expected_bundle);
            @(negedge src_clk); status_update = 0;
            attempts = 0;
            while ((delivered <= before_delivery || !received_valid || received !== expected_bundle)
                   && attempts < 100) begin
                @(negedge dst_clk); #1; attempts = attempts + 1;
            end
            if (delivered <= before_delivery || !received_valid || received !== expected_bundle ||
                !claimed || joystick !== expected_joystick ||
                keypad_claimed !== (controller != 4) || numstick_enabled !== (controller == 4))
                $fatal(1, "delivery type=%h bundle=%h/%h joystick=%h/%h claimed=%b Numstick=%b",
                    controller, received, expected_bundle, joystick, expected_joystick,
                    claimed, numstick_enabled);
            checks = checks + 1;
        end
    endtask

    task expect_fallback;
        integer attempts;
        begin
            attempts = 0;
            while ((received_valid || claimed) && attempts < 100) begin
                @(negedge dst_clk); #1; attempts = attempts + 1;
            end
            if (received_valid || claimed || keypad_claimed || received !== 0 || joystick !== usb_word || !numstick_enabled)
                $fatal(1, "fallback lost USB, retained metadata/buttons, or did not restore Numstick");
            checks = checks + 1;
        end
    endtask

    initial begin
        repeat (4) @(negedge src_clk);
        reset = 0; enable = 1; status_valid = 1; raw_type = 8'h0b;
        repeat (3) @(negedge src_clk);
        if (snapshot_valid) $fatal(1, "a validity level accepted an incomplete report");
        expect_fallback();
        send_report(8'h0b, 32'h00000080, 8, 128, 128, 32'h00000010, 32'h00000010);

        // A new supported type without a complete report cannot alter either
        // the old buttons or their ownership. The driver publishes both at once.
        @(negedge src_clk); raw_type = 8'h01; raw_buttons = 32'h00000101;
        repeat (2) @(negedge src_clk);
        if (!snapshot_valid || snapshot !== 32'h00000010)
            $fatal(1, "ownership changed before the new complete report");
        checks = checks + 1;
        send_report(8'h01, 32'h00000101, 8, 128, 128, 32'h00200210, 32'h000003d0);
        send_report(8'h22, 32'h00000108, 8, 128, 128, 32'h00400280, 32'h00000380);
        send_report(8'h0e, 32'h00000204, 7, 255, 128, 32'h00600441, 32'h000005c1);

        // A non-keypad controller stays connected while USB supplies its missing
        // actions and all twelve keypad inputs. Fake keypad bits are ignored.
        usb_word = 32'hfe1a06f2;
        send_report(8'h04, 32'hffffffff, 3, 0, 255, 32'h00a00035, 32'h001a06f5);
        send_report(8'h04, 32'hfffffffc, 8, 255, 0, 32'h00a00000, 32'h001a06c0);
        if (!claimed || keypad_claimed || !numstick_enabled)
            $fatal(1, "Atari7800 was disconnected or incorrectly claimed the keypad");
        usb_word = 32'ha5e001ff;

        // The standalone Atari keypad owns numbers only. Its HAT, axes and
        // low action bits are intentionally noise in these fixtures.
        send_report(8'h2b, 32'h000400ff, 0, 0, 255, 32'h00840000, 32'h000401ff);
        send_report(8'h2b, 32'h00000000, 7, 255, 0, 32'h00800000, 32'h000001ff);
        usb_word = 32'hfe000052;
        #1;
        if (joystick !== 32'h00000052 || !claimed || numstick_enabled)
            $fatal(1, "released keypad lost ownership or prevented live USB actions");
        checks = checks + 1;

        // Timeout releases the whole external contribution and its ownership.
        repeat (33) @(negedge src_clk);
        if (snapshot_valid || snapshot !== 0) $fatal(1, "timeout retained source metadata");
        expect_fallback();
        send_report(8'h2b, 32'h00020000, 8, 128, 128, 32'h00880000, 32'h00080052);

        // Link failure must beat a simultaneous update, regardless of type.
        @(negedge src_clk);
        link_fault = 1; status_update = 1; raw_type = 8'h0b; raw_buttons = 32'h80;
        @(posedge src_clk); #1;
        if (snapshot_valid || snapshot !== 0) $fatal(1, "fault did not dominate metadata update");
        @(negedge src_clk); link_fault = 0; status_update = 0;
        expect_fallback();
        send_report(8'h2f, 32'h00000004, 8, 128, 128, 32'h00000010, 32'h00000010);

        // A foreign controller invalidates the previous input rather than
        // accidentally keeping its keypad or partial USB mask alive.
        @(negedge src_clk); raw_type = 8'h7f; raw_buttons = 32'hffffffff; status_update = 1;
        @(posedge src_clk); #1;
        if (snapshot_valid || snapshot !== 0) $fatal(1, "unsupported type retained a snapshot");
        @(negedge src_clk); status_update = 0;
        expect_fallback();
        send_report(8'h22, 32'h00000001, 8, 128, 128, 32'h00400010, 32'h00000010);

        #1234; reset = 1; #1;
        if (snapshot_valid || snapshot !== 0 || received_valid || received !== 0 || claimed ||
            joystick !== usb_word || !numstick_enabled)
            $fatal(1, "asynchronous reset did not release buttons and ownership together");
        repeat (3) @(negedge src_clk); reset = 0;
        repeat (8) @(negedge src_clk);
        expect_fallback();
        $display("RESULT {\"test\":\"profile3_snapshot\",\"destination_half_period_ps\":%0d,\"checks\":%0d,\"delivered\":%0d,\"status\":\"PASS\"}",
            DST_HALF_PS, checks, delivered);
        $finish;
    end
    initial begin #20000000; $fatal(1, "profile3 snapshot test timed out"); end
endmodule
