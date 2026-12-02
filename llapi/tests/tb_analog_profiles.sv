// SPDX-License-Identifier: GPL-2.0-or-later
`timescale 1ns/1ps
// Synthetic unsigned-axis contract; these coordinates are not captures of
// 5200 or Intellivision firmware, nor a calibration of either physical device.
module tb_analog_profiles;
    reg [7:0] raw_type = 6;
    reg [31:0] raw_buttons = 32'd1 << 8; // keypad 1 held throughout
    reg [7:0] raw_hat = 0;
    reg [7:0] raw_axis_x = 128, raw_axis_y = 128;
    wire supported, custom_supported;
    wire [31:0] joystick, custom_joystick;
    integer checks = 0;
    integer samples [0:9];
    integer region [0:9];

    jaguar_llapi_decode #(.PROFILE(3)) defaults (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .raw_axis_x(raw_axis_x), .raw_axis_y(raw_axis_y),
        .supported(supported), .joystick(joystick)
    );
    jaguar_llapi_decode #(
        .PROFILE(3),
        .ATARI5200_AXIS_LOW(96), .ATARI5200_AXIS_HIGH(160),
        .ATARI5200_SWAP_XY(1), .ATARI5200_INVERT_X(1), .ATARI5200_INVERT_Y(0),
        .INTELLIVISION_AXIS_LOW(80), .INTELLIVISION_AXIS_HIGH(176),
        .INTELLIVISION_SWAP_XY(0), .INTELLIVISION_INVERT_X(0), .INTELLIVISION_INVERT_Y(1)
    ) custom (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .raw_axis_x(raw_axis_x), .raw_axis_y(raw_axis_y),
        .supported(custom_supported), .joystick(custom_joystick)
    );

    task verify_default(input [3:0] directions);
        reg [31:0] expected;
        begin
            expected = (32'd1 << 9) | directions;
            #1;
            if (!supported || joystick !== expected)
                $fatal(1, "analog default type=%0d axes=%0d,%0d hat=%0d joy=%h/%h valid=%b",
                    raw_type, raw_axis_x, raw_axis_y, raw_hat, joystick, expected, supported);
            checks = checks + 1;
        end
    endtask
    task verify_custom(input integer x, input integer y, input [3:0] directions);
        reg [31:0] expected;
        begin
            raw_axis_x = x;
            raw_axis_y = y;
            expected = (32'd1 << 9) | directions;
            #1;
            if (!custom_supported || custom_joystick !== expected)
                $fatal(1, "analog custom type=%0d axes=%0d,%0d joy=%h/%h valid=%b",
                    raw_type, raw_axis_x, raw_axis_y, custom_joystick, expected, custom_supported);
            checks = checks + 1;
        end
    endtask

    reg [3:0] directions;
    initial begin
        // Independent boundary fixtures: equality at either limit is neutral.
        samples[0] = 0;   region[0] = -1;
        samples[1] = 49;  region[1] = -1;
        samples[2] = 50;  region[2] = 0;
        samples[3] = 51;  region[3] = 0;
        samples[4] = 127; region[4] = 0;
        samples[5] = 128; region[5] = 0;
        samples[6] = 199; region[6] = 0;
        samples[7] = 200; region[7] = 0;
        samples[8] = 201; region[8] = 1;
        samples[9] = 255; region[9] = 1;
        for (integer device = 0; device < 2; device = device + 1) begin
            raw_type = device == 0 ? 6 : 14;
            for (integer x = 0; x < 10; x = x + 1) begin
                for (integer y = 0; y < 10; y = y + 1) begin
                    raw_axis_x = samples[x]; raw_axis_y = samples[y];
                    directions = 0;
                    if (region[x] == -1) directions[1] = 1;
                    if (region[x] == 1) directions[0] = 1;
                    if (region[y] == -1) directions[3] = 1;
                    if (region[y] == 1) directions[2] = 1;
                    verify_default(directions);
                end
            end
            // A HAT claiming a different direction cannot override the axes.
            raw_axis_x = 255; raw_axis_y = 0;
            for (integer hat = 0; hat < 256; hat = hat + 1) begin
                raw_hat = hat;
                verify_default(4'b1001); // up-right throughout
            end
            raw_axis_x = 128; raw_axis_y = 128;
            verify_default(4'b0000); // no retained direction after release
        end

        // Swap is applied before inversion. These expectations intentionally
        // use explicit coordinates rather than reimplementing the transform.
        raw_type = 6;
        verify_custom(128, 128, 4'b0000);
        verify_custom(128,   0, 4'b0001);
        verify_custom(128, 255, 4'b0010);
        verify_custom(  0, 128, 4'b1000);
        verify_custom(255, 128, 4'b0100);
        verify_custom(  0,   0, 4'b1001);
        verify_custom(255, 255, 4'b0110);
        verify_custom(128,  95, 4'b0000); // inverted X == high 160
        verify_custom(128,  94, 4'b0001);
        verify_custom(128, 159, 4'b0000); // inverted X == low 96
        verify_custom(128, 160, 4'b0010);
        verify_custom( 96, 128, 4'b0000);
        verify_custom( 95, 128, 4'b1000);
        verify_custom(160, 128, 4'b0000);
        verify_custom(161, 128, 4'b0100);

        raw_type = 14;
        verify_custom(128, 128, 4'b0000);
        verify_custom( 79, 128, 4'b0010);
        verify_custom( 80, 128, 4'b0000);
        verify_custom(176, 128, 4'b0000);
        verify_custom(177, 128, 4'b0001);
        verify_custom(128,  79, 4'b0000); // inverted Y == high 176
        verify_custom(128,  78, 4'b0100);
        verify_custom(128, 175, 4'b0000); // inverted Y == low 80
        verify_custom(128, 176, 4'b1000);
        verify_custom(  0,   0, 4'b0110);
        verify_custom(255, 255, 4'b1001);

        // The extra parameters are type-specific and cannot modify a digital
        // Jaguar, even with both axes held against the extremes.
        raw_type = 11;
        raw_hat = 6;
        verify_custom(0, 255, 4'b0010);
        verify_custom(255, 0, 4'b0010);

        // A keypad-only accessory never acquires directions from any axes/HAT,
        // including when non-default analogue calibration parameters are set.
        raw_type = 43;
        verify_custom(0, 255, 4'b0000);
        verify_custom(255, 0, 4'b0000);

        $display("RESULT {\"test\":\"analog_profiles\",\"checks\":%0d,\"status\":\"PASS\"}", checks);
        $finish;
    end
endmodule
