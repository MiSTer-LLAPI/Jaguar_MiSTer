// SPDX-License-Identifier: GPL-2.0-or-later
`timescale 1ns/1ps
// Documentary fixtures: Bliss-Box button layouts rows 74-81 (FW3/4),
// DeviceBuddy ebebde0 controller IDs. These are not physical report captures.
module tb_controller_profiles;
    reg [7:0] raw_type = 0;
    reg [31:0] raw_buttons = 0;
    reg [7:0] raw_hat = 8;
    reg [7:0] raw_axis_x = 8'h80, raw_axis_y = 8'h80;
    wire supported;
    wire [31:0] joystick;
    wire [2:0] input_kind, legacy_kind1, legacy_kind2;
    integer checks = 0;

    jaguar_llapi_decode #(.PROFILE(3)) dut (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .raw_axis_x(raw_axis_x), .raw_axis_y(raw_axis_y),
        .supported(supported), .joystick(joystick), .input_kind(input_kind)
    );
    jaguar_llapi_decode #(.PROFILE(1)) legacy1 (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .raw_axis_x(raw_axis_x), .raw_axis_y(raw_axis_y),
        .supported(), .joystick(), .input_kind(legacy_kind1)
    );
    jaguar_llapi_decode #(.PROFILE(2)) legacy2 (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .raw_axis_x(raw_axis_x), .raw_axis_y(raw_axis_y),
        .supported(), .joystick(), .input_kind(legacy_kind2)
    );

    localparam integer RIGHT = 0, LEFT = 1, DOWN = 2, UP = 3;
    localparam integer A = 4, B = 5, C = 6, OPTION = 7, PAUSE = 8;
    localparam integer KEY1 = 9, ZERO = 18, STAR = 19, HASH = 20;

    function integer accepted(input integer device_id);
        case (device_id)
            1, 4, 6, 11, 14, 34, 43, 47: accepted = 1;
            default: accepted = 0;
        endcase
    endfunction

    function integer digital(input integer device_id);
        digital = device_id == 1 || device_id == 4 || device_id == 11 || device_id == 34 || device_id == 47;
    endfunction
    function integer analog(input integer device_id);
        analog = device_id == 6 || device_id == 14;
    endfunction
    function [2:0] kind_for_type(input integer device_id);
        case (device_id)
            1: kind_for_type = 1;
            34: kind_for_type = 2;
            14: kind_for_type = 3;
            43: kind_for_type = 4;
            4: kind_for_type = 5;
            default: kind_for_type = 0;
        endcase
    endfunction

    // Enumerate labelled controls from the source table independently of RTL.
    function integer control_for_raw(input integer device_id, input integer raw_bit);
        begin
            control_for_raw = -1;
            if (device_id == 4) begin
                // FW3/4 row74 has exactly two physical actions, no keypad.
                // The old FW1/2 "both buttons" bit must not become Jaguar C.
                if (raw_bit == 0) control_for_raw = A;
                if (raw_bit == 1) control_for_raw = B;
            end else if (raw_bit >= 8 && raw_bit <= 16)
                control_for_raw = KEY1 + raw_bit - 8;
            else case (raw_bit)
                17: control_for_raw = STAR;
                18: control_for_raw = ZERO;
                19: control_for_raw = HASH;
                default: begin
                    case (device_id)
                        11: case (raw_bit)
                            7: control_for_raw = A;
                            1: control_for_raw = B;
                            0: control_for_raw = C;
                            4: control_for_raw = OPTION;
                            5: control_for_raw = PAUSE;
                        endcase
                        47: case (raw_bit)
                            2: control_for_raw = A; // NTT Y
                            0: control_for_raw = B; // NTT B
                            1: control_for_raw = C; // NTT A
                            4: control_for_raw = OPTION;
                            5: control_for_raw = PAUSE;
                        endcase
                        1: case (raw_bit)
                            0: control_for_raw = A; // left/yellow
                            1: control_for_raw = B; // right/red
                        endcase
                        34: case (raw_bit)
                            0: control_for_raw = A;
                            1: control_for_raw = B;
                            2: control_for_raw = C; // purple
                            3: control_for_raw = OPTION; // blue
                        endcase
                        6: case (raw_bit)
                            0: control_for_raw = A; // 5200 upper fire
                            1: control_for_raw = B; // 5200 lower fire
                            2: control_for_raw = C; // physical Reset, never core reset
                            4: control_for_raw = OPTION; // selected sheet contract
                            5: control_for_raw = PAUSE;
                        endcase
                        14: case (raw_bit)
                            0: control_for_raw = A; // Intellivision lower left
                            1: control_for_raw = B; // common top buttons
                            2: control_for_raw = C; // lower right
                        endcase
                    endcase
                end
            endcase
        end
    endfunction

    task verify(input integer valid_expected, input [31:0] expected);
        begin
            #1;
            if (supported !== (valid_expected != 0) || joystick !== expected)
                $fatal(1, "profile3 type=%0d raw=%h hat=%0d axes=%0d,%0d valid=%b/%0d joy=%h/%h",
                    raw_type, raw_buttons, raw_hat, raw_axis_x, raw_axis_y,
                    supported, valid_expected, joystick, expected);
            if (input_kind !== (valid_expected ? kind_for_type(raw_type) : 3'd0) ||
                legacy_kind1 !== 0 || legacy_kind2 !== 0)
                $fatal(1, "wrong composition kind type=%0d kind=%0d legacy=%0d/%0d",
                    raw_type, input_kind, legacy_kind1, legacy_kind2);
            checks = checks + 1;
        end
    endtask

    reg [31:0] expected;
    reg [3:0] directions;
    integer target;
    initial begin
        // Unsupported IDs may carry arbitrary data: none may activate a button.
        // This explicitly rejects plain SNES 27, FC NTT 71, A7800FB 77 and errors.
        raw_buttons = 32'hffffffff;
        raw_hat = 0;
        for (integer device_id = 0; device_id < 256; device_id = device_id + 1) begin
            raw_type = device_id;
            expected = 0;
            if (accepted(device_id)) begin
                if (digital(device_id)) expected[UP] = 1;
                for (integer b = 0; b < 32; b = b + 1) begin
                    target = control_for_raw(device_id, b);
                    if (target >= 0) expected[target] = 1;
                end
            end
            verify(accepted(device_id), expected);
        end

        for (integer device_id = 0; device_id < 256; device_id = device_id + 1) begin
            if (accepted(device_id)) begin
                raw_type = device_id;
                raw_hat = 8;
                // Every raw bit, including unused extras, must press and release
                // exactly its documented destination (or no destination).
                for (integer b = 0; b < 32; b = b + 1) begin
                    raw_buttons = 32'd1 << b;
                    expected = 0;
                    target = control_for_raw(device_id, b);
                    if (target >= 0) expected[target] = 1;
                    verify(1, expected);
                    raw_buttons = 0;
                    verify(1, 0);
                end
                // Enumerate compass coordinates, including all neutral/invalid
                // HAT bytes; do not infer directions from keypad button bits.
                for (integer hat = 0; hat < 256; hat = hat + 1) begin
                    raw_hat = hat;
                    directions = 0;
                    if (digital(device_id)) begin
                        if (hat == 1 || hat == 2 || hat == 3) directions[RIGHT] = 1;
                        if (hat == 5 || hat == 6 || hat == 7) directions[LEFT] = 1;
                        if (hat == 3 || hat == 4 || hat == 5) directions[DOWN] = 1;
                        if (hat == 0 || hat == 1 || hat == 7) directions[UP] = 1;
                    end
                    verify(1, {28'd0, directions});
                end
                // Independent simultaneous keypad, action and diagonal inputs.
                raw_buttons = (32'd1 << 8) | (32'd1 << 17) | (32'd1 << 19) | 3;
                raw_hat = 3; // down-right
                if (analog(device_id)) begin
                    raw_axis_x = 201; raw_axis_y = 201;
                end
                expected = device_id == 4 ? 0 :
                    (32'd1 << KEY1) | (32'd1 << STAR) | (32'd1 << HASH);
                if (digital(device_id) || analog(device_id)) expected = expected | 5;
                target = control_for_raw(device_id, 0);
                if (target >= 0) expected[target] = 1;
                target = control_for_raw(device_id, 1);
                if (target >= 0) expected[target] = 1;
                verify(1, expected);
                // Digital profiles must ignore even extreme analogue values.
                if (!analog(device_id)) begin
                    raw_axis_x = 0; raw_axis_y = 255;
                    verify(1, expected);
                    raw_axis_x = 255; raw_axis_y = 0;
                    verify(1, expected);
                end
                raw_axis_x = 128; raw_axis_y = 128;
                raw_hat = 8; raw_buttons = 0;
                verify(1, 0);
            end
        end

        // The old documentary Star-on-HID3 hypothesis must never leak into
        // profile 3: bit 2 is ignored on Jaguar and A on SNES NTT.
        raw_type = 11; raw_buttons = 4;
        verify(1, 0);
        raw_type = 47;
        verify(1, 32'd1 << A);
        raw_type = 27;
        verify(0, 0);
        $display("RESULT {\"test\":\"controller_profiles\",\"checks\":%0d,\"status\":\"PASS\"}", checks);
        $finish;
    end
endmodule
