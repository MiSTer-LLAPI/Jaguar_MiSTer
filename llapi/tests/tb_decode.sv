`timescale 1ns/1ps
module tb_decode;
    reg [7:0] raw_type = 0, raw_hat = 8;
    reg [31:0] raw_buttons = 0;
    wire [31:0] joy_current, joy_historical, joy_disabled, joy_unknown;
    wire valid_current, valid_historical, valid_disabled, valid_unknown;
    integer checks = 0;
    jaguar_llapi_decode #(.PROFILE(1)) current_profile (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .supported(valid_current), .joystick(joy_current));
    jaguar_llapi_decode #(.PROFILE(2)) historical_profile (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .supported(valid_historical), .joystick(joy_historical));
    jaguar_llapi_decode disabled_profile (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .supported(valid_disabled), .joystick(joy_disabled));
    jaguar_llapi_decode #(.PROFILE(99)) unknown_profile (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .supported(valid_unknown), .joystick(joy_unknown));

    // Independently enumerated controller controls, rather than HDL assignments.
    function integer destination(input integer raw_bit, input integer profile);
        case (raw_bit)
            7: destination = 4;  // A
            1: destination = 5;  // B
            0: destination = 6;  // C
            4: destination = 7;  // Option
            5: destination = 8;  // Pause
            8: destination = 9;
            9: destination = 10;
            10: destination = 11;
            11: destination = 12;
            12: destination = 13;
            13: destination = 14;
            14: destination = 15;
            15: destination = 16;
            16: destination = 17;
            18: destination = 18; // zero
            17: destination = profile == 1 ? 19 : -1;
            2: destination = profile == 2 ? 19 : -1;
            19: destination = 20; // hash
            default: destination = -1;
        endcase
    endfunction
    task verify(input [31:0] expected_current, input [31:0] expected_historical);
        #1;
        if (joy_current !== expected_current || joy_historical !== expected_historical)
            $fatal(1, "decode type=%h raw=%h hat=%h current=%h/%h historical=%h/%h",
                raw_type, raw_buttons, raw_hat, joy_current, expected_current,
                joy_historical, expected_historical);
        if (valid_disabled || valid_unknown || joy_disabled !== 0 || joy_unknown !== 0)
            $fatal(1, "disabled/unknown profile enabled external input");
        checks = checks + 1;
    endtask
    reg [31:0] expected_current, expected_historical;
    reg [3:0] directions;
    integer target;
    initial begin
        raw_buttons = 32'hffffffff;
        for (integer id = 0; id < 256; id = id + 1) begin
            raw_type = id;
            if (id == 11) verify(32'h001ffff0, 32'h001ffff0);
            else verify(0, 0);
            if (valid_current !== (id == 11) || valid_historical !== (id == 11))
                $fatal(1, "wrong profile type acceptance %0d", id);
        end
        raw_type = 11;
        for (integer bit_index = 0; bit_index < 32; bit_index = bit_index + 1) begin
            raw_buttons = 32'd1 << bit_index;
            expected_current = 0;
            expected_historical = 0;
            target = destination(bit_index, 1);
            if (target >= 0) expected_current[target] = 1;
            target = destination(bit_index, 2);
            if (target >= 0) expected_historical[target] = 1;
            verify(expected_current, expected_historical);
            raw_buttons = 0;
            verify(0, 0);
        end
        for (integer hat = 0; hat < 256; hat = hat + 1) begin
            raw_hat = hat;
            directions = 0;
            // Compass coordinates provide a separate reference for diagonals.
            if (hat == 1 || hat == 2 || hat == 3) directions[0] = 1;
            if (hat == 5 || hat == 6 || hat == 7) directions[1] = 1;
            if (hat == 3 || hat == 4 || hat == 5) directions[2] = 1;
            if (hat == 0 || hat == 1 || hat == 7) directions[3] = 1;
            verify({28'd0, directions}, {28'd0, directions});
        end
        raw_hat = 1;
        raw_buttons = 32'hffffffff;
        verify(32'h001ffff9, 32'h001ffff9);
        raw_buttons = 0;
        raw_hat = 8'hff;
        verify(0, 0);
        $display("RESULT {\"test\":\"decode\",\"checks\":%0d,\"status\":\"PASS\"}", checks);
        $finish;
    end
endmodule
