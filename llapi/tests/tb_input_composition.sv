// SPDX-License-Identifier: GPL-2.0-or-later
// Exercise the user-visible ownership contract independently of raw HID maps.
`timescale 1ns/1ps
module tb_input_composition;
    reg source_valid = 0;
    reg [31:0] snapshot = 0, usb_word = 32'ha500010f;
    wire [31:0] joystick [0:4];
    wire [4:0] claimed, keypad_claimed, numstick_enabled;
    reg requested = 0, swap_p1p2 = 0;
    reg [1:0] port_keypad_valid = 0;
    integer checks = 0;

    genvar index;
    generate for (index = 0; index < 5; index = index + 1) begin : profiles
        localparam integer SELECTED_PROFILE = index == 4 ? 99 : index;
        jaguar_llapi_input_compose #(.PROFILE(SELECTED_PROFILE)) compose (
            .source_valid(source_valid), .snapshot(snapshot), .usb_joystick(usb_word),
            .external_valid(claimed[index]), .keypad_valid(keypad_claimed[index]),
            .joystick(joystick[index]));
        jaguar_llapi_numstick_policy #(.PROFILE(SELECTED_PROFILE)) policy (
            .requested(requested), .swap_p1p2(swap_p1p2),
            .keypad_valid(port_keypad_valid), .enabled(numstick_enabled[index]));
    end endgenerate

    // Enumerate missing physical controls by their Jaguar control names/order,
    // rather than copying the implementation's packed masks.
    function integer supplied_by_pad(input integer kind, input integer control);
        case (kind)
            0: supplied_by_pad = 1;
            1: supplied_by_pad = !(control == 6 || control == 7 || control == 8);
            2: supplied_by_pad = control != 8;
            3: supplied_by_pad = !(control == 7 || control == 8);
            4: supplied_by_pad = control >= 9;
            5: supplied_by_pad = control <= 5;
            default: supplied_by_pad = 0;
        endcase
    endfunction

    task verify;
        reg [31:0] wanted;
        reg expected_valid, expected_keypad, expected_numstick;
        integer kind;
        begin
            #1;
            kind = snapshot[23:21];
            for (integer profile = 0; profile < 5; profile = profile + 1) begin
                wanted = usb_word;
                expected_valid = 0;
                expected_keypad = 0;
                if (source_valid && (profile == 1 || profile == 2)) begin
                    wanted = snapshot;
                    expected_valid = 1;
                    expected_keypad = 1;
                end else if (source_valid && profile == 3 && kind <= 5) begin
                    wanted = 0;
                    expected_valid = 1;
                    expected_keypad = kind != 5;
                    for (integer control = 0; control <= 20; control = control + 1)
                        wanted[control] = supplied_by_pad(kind, control) ? snapshot[control] : usb_word[control];
                end
                if (joystick[profile] !== wanted || claimed[profile] !== expected_valid)
                    $fatal(1, "profile=%0d kind=%0d valid=%b joy=%h/%h claim=%b/%b",
                        profile, kind, source_valid, joystick[profile], wanted,
                        claimed[profile], expected_valid);
                if (keypad_claimed[profile] !== expected_keypad)
                    $fatal(1, "profile=%0d kind=%0d keypad=%b/%b connected=%b",
                        profile, kind, keypad_claimed[profile], expected_keypad, claimed[profile]);
                expected_numstick = requested;
                if (profile == 3 && (swap_p1p2 ? port_keypad_valid[1] : port_keypad_valid[0]))
                    expected_numstick = 0;
                if (numstick_enabled[profile] !== expected_numstick)
                    $fatal(1, "Numstick profile=%0d requested=%b swap=%b ports=%b",
                        profile, requested, swap_p1p2, port_keypad_valid);
                checks = checks + 1;
            end
        end
    endtask

    initial begin
        // Drive a real input event after elaboration; declaration initializers
        // precede always-@* sensitivity activation in some simulator schedules.
        #1; usb_word = 32'h5aa5010f;
        verify();
        source_valid = 1;
        for (integer kind = 0; kind < 8; kind = kind + 1) begin
            // Reserved high bits and ownership must never leak as Jaguar keys.
            snapshot = 32'ha5000000 | (kind << 21) | 32'h001fffff;
            usb_word = 0;
            verify();
            snapshot = kind << 21;
            usb_word = 32'hffffffff;
            verify();
            // Check every USB bit, including preservation of high bits when
            // falling back, and every actual external Jaguar button bit.
            for (integer bit_index = 0; bit_index < 32; bit_index = bit_index + 1) begin
                snapshot = kind << 21;
                usb_word = 32'd1 << bit_index;
                verify();
            end
            for (integer button = 0; button <= 20; button = button + 1) begin
                snapshot = (kind << 21) | (32'd1 << button);
                usb_word = 32'ha50001ff;
                verify();
                snapshot = kind << 21;
                verify(); // key release must not leave the former key held
            end
            source_valid = 0;
            snapshot = (kind << 21) | 32'h001fffff;
            usb_word = 32'hf5a60183;
            verify();
            source_valid = 1;
        end

        // A released but valid keypad retains priority. Test both player orders
        // and all per-port validity combinations, including disconnect fallback.
        snapshot = 0;
        for (integer req = 0; req < 2; req = req + 1)
            for (integer swap = 0; swap < 2; swap = swap + 1)
                for (integer ports = 0; ports < 4; ports = ports + 1) begin
                    requested = req;
                    swap_p1p2 = swap;
                    port_keypad_valid = ports;
                    verify();
                end
        $display("RESULT {\"test\":\"input_composition\",\"checks\":%0d,\"status\":\"PASS\"}", checks);
        $finish;
    end
endmodule
