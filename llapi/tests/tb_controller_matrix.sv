// SPDX-License-Identifier: GPL-2.0-or-later
`timescale 1ns/1ps
// Exercise the real Jaguar matrix using independently enumerated physical
// contacts. This checks what the emulated console reads, beyond decoder words.
module tb_controller_matrix;
    reg [7:0] raw_type = 11;
    reg [31:0] raw_buttons = 0;
    reg [7:0] raw_hat = 8;
    reg [3:0] col_n = 4'b1111;
    wire supported;
    wire [31:0] joystick;
    wire [5:0] row_n;
    integer checks = 0;

    jaguar_llapi_decode #(.PROFILE(3)) decode (
        .raw_type(raw_type), .raw_buttons(raw_buttons), .raw_hat(raw_hat),
        .raw_axis_x(8'h80), .raw_axis_y(8'h80),
        .supported(supported), .joystick(joystick)
    );
    jag_controller_mux matrix (
        .col_n(col_n), .row_n(row_n),
        .but_right(joystick[0]), .but_left(joystick[1]),
        .but_down(joystick[2]), .but_up(joystick[3]),
        .but_a(joystick[4]), .but_b(joystick[5]), .but_c(joystick[6]),
        .but_option(joystick[7]), .but_pause(joystick[8]),
        .but_1(joystick[9]), .but_2(joystick[10]), .but_3(joystick[11]),
        .but_4(joystick[12]), .but_5(joystick[13]), .but_6(joystick[14]),
        .but_7(joystick[15]), .but_8(joystick[16]), .but_9(joystick[17]),
        .but_0(joystick[18]), .but_star(joystick[19]), .but_hash(joystick[20])
    );

    // Device-independent physical keypad contact table: digit -> column,row.
    // 10 denotes Star and 11 Hash; 0 denotes the key labelled Zero.
    function integer key_column(input integer key);
        case (key)
            1, 4, 7, 10: key_column = 1;
            2, 5, 8, 0: key_column = 2;
            3, 6, 9, 11: key_column = 3;
            default: key_column = -1;
        endcase
    endfunction
    function integer key_row(input integer key);
        case (key)
            1, 2, 3: key_row = 2;
            4, 5, 6: key_row = 3;
            7, 8, 9: key_row = 4;
            0, 10, 11: key_row = 5;
            default: key_row = -1;
        endcase
    endfunction
    function integer key_raw(input integer key);
        case (key)
            0: key_raw = 18;
            10: key_raw = 17;
            11: key_raw = 19;
            default: key_raw = key + 7;
        endcase
    endfunction

    task read_rows(input [5:0] expected);
        begin
            #1;
            if (!supported || row_n !== expected)
                $fatal(1, "matrix type=%0d raw=%h hat=%0d col_n=%b rows=%b expected=%b valid=%b",
                    raw_type, raw_buttons, raw_hat, col_n, row_n, expected, supported);
            checks = checks + 1;
        end
    endtask
    task verify_contact(input integer column, input integer row);
        reg [5:0] expected;
        begin
            for (integer c = 0; c < 4; c = c + 1) begin
                col_n = ~(4'b1 << c);
                expected = 6'b111111;
                if (c == column) expected[row] = 0;
                read_rows(expected);
            end
            col_n = 4'b1111;
            read_rows(6'b111111);
        end
    endtask
    integer controller;
    reg [5:0] expected;
    initial begin
        for (integer index = 0; index < 7; index = index + 1) begin
            case (index)
                0: controller = 11;
                1: controller = 47;
                2: controller = 1;
                3: controller = 34;
                4: controller = 6;
                5: controller = 14;
                6: controller = 43;
            endcase
            raw_type = controller;
            for (integer key = 0; key < 12; key = key + 1) begin
                raw_buttons = 32'd1 << key_raw(key);
                verify_contact(key_column(key), key_row(key));
                raw_buttons = 0;
                verify_contact(-1, -1);
            end
            // Same row across three columns: selecting one column must not
            // pick a neighbouring key. The top keypad row is 1, 2, 3.
            raw_buttons = (32'd1 << 8) | (32'd1 << 9) | (32'd1 << 10);
            for (integer c = 0; c < 4; c = c + 1) begin
                col_n = ~(4'b1 << c);
                expected = 6'b111111;
                if (c != 0) expected[2] = 0;
                read_rows(expected);
            end
            // Multiple buttons on a single column remain independently low.
            raw_buttons = (32'd1 << 8) | (32'd1 << 11) | (32'd1 << 14) | (32'd1 << 17);
            col_n = 4'b1101;
            read_rows(6'b000011); // Star,7,4,1 down; B and unused row released
            raw_buttons = 0;
            read_rows(6'b111111);
        end

        // The original Jaguar's action contacts occupy four columns and Pause
        // is on row zero. Check all five actions against the actual matrix.
        raw_type = 11;
        raw_buttons = 32'd1 << 7; verify_contact(0, 1); // A
        raw_buttons = 32'd1 << 1; verify_contact(1, 1); // B
        raw_buttons = 32'd1 << 0; verify_contact(2, 1); // C
        raw_buttons = 32'd1 << 4; verify_contact(3, 1); // Option
        raw_buttons = 32'd1 << 5; verify_contact(0, 0); // Pause
        raw_buttons = 0;
        raw_hat = 0; verify_contact(0, 5); // Up
        raw_hat = 2; verify_contact(0, 2); // Right
        raw_hat = 4; verify_contact(0, 4); // Down
        raw_hat = 6; verify_contact(0, 3); // Left
        raw_hat = 8; verify_contact(-1, -1);
        $display("RESULT {\"test\":\"controller_matrix\",\"checks\":%0d,\"status\":\"PASS\"}", checks);
        $finish;
    end
endmodule
