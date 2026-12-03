// SPDX-License-Identifier: GPL-2.0-or-later
// Explicit documentary profiles, not evidence of the installed adapter firmware.
// PROFILE 0: disabled. PROFILE 1: vendor FW3/4-style HID layout, Star HID18.
// PROFILE 2: historical table hypothesis, Star HID3. Never alias the two keys.
// PROFILE 3: explicit per-controller mappings, with keypad capability by type.
// The caller explicitly selects the profile and its HIDn -> payload bit n-1
// contract. Controller type 0x0b is part of that contract, not a universal ID.
module jaguar_llapi_decode #(
    parameter integer PROFILE = 0,
    // Experimental unsigned XY contract from the published Coleco LLAPI core.
    // These are explicit build-time choices, not measured/calibrated hardware.
    parameter integer ATARI5200_AXIS_LOW = 50,
    parameter integer ATARI5200_AXIS_HIGH = 200,
    parameter bit ATARI5200_SWAP_XY = 0,
    parameter bit ATARI5200_INVERT_X = 0,
    parameter bit ATARI5200_INVERT_Y = 0,
    parameter integer INTELLIVISION_AXIS_LOW = 50,
    parameter integer INTELLIVISION_AXIS_HIGH = 200,
    parameter bit INTELLIVISION_SWAP_XY = 0,
    parameter bit INTELLIVISION_INVERT_X = 0,
    parameter bit INTELLIVISION_INVERT_Y = 0
) (
    input  wire [7:0]  raw_type,
    input  wire [31:0] raw_buttons,
    input  wire [7:0]  raw_hat,
    input  wire [7:0]  raw_axis_x,
    input  wire [7:0]  raw_axis_y,
    output wire        supported,
    output reg  [2:0]  input_kind,
    output reg  [31:0] joystick
);
    localparam [7:0] TYPE_COLECO = 8'h01,
                     TYPE_ATARI7800 = 8'h04,
                     TYPE_ATARI5200 = 8'h06,
                     TYPE_JAGUAR = 8'h0b,
                     TYPE_INTELLIVISION = 8'h0e,
                     TYPE_COLECO_SAC = 8'h22,
                     TYPE_ATARI_KEYPAD = 8'h2b,
                     TYPE_SNES_NTT = 8'h2f;
    wire digital_type = raw_type == TYPE_JAGUAR || raw_type == TYPE_COLECO ||
                        raw_type == TYPE_COLECO_SAC || raw_type == TYPE_SNES_NTT ||
                        raw_type == TYPE_ATARI7800;
    wire analog_type = raw_type == TYPE_ATARI5200 || raw_type == TYPE_INTELLIVISION;
    assign supported = ((PROFILE == 1 || PROFILE == 2) && raw_type == TYPE_JAGUAR) ||
                       (PROFILE == 3 && (digital_type || analog_type || raw_type == TYPE_ATARI_KEYPAD));

    wire axis_swap = raw_type == TYPE_ATARI5200 ? ATARI5200_SWAP_XY : INTELLIVISION_SWAP_XY;
    wire invert_x = raw_type == TYPE_ATARI5200 ? ATARI5200_INVERT_X : INTELLIVISION_INVERT_X;
    wire invert_y = raw_type == TYPE_ATARI5200 ? ATARI5200_INVERT_Y : INTELLIVISION_INVERT_Y;
    wire [7:0] axis_x_source = axis_swap ? raw_axis_y : raw_axis_x;
    wire [7:0] axis_y_source = axis_swap ? raw_axis_x : raw_axis_y;
    wire [7:0] axis_x = invert_x ? (8'd255 - axis_x_source) : axis_x_source;
    wire [7:0] axis_y = invert_y ? (8'd255 - axis_y_source) : axis_y_source;
    wire [7:0] axis_low = raw_type == TYPE_ATARI5200 ? ATARI5200_AXIS_LOW : INTELLIVISION_AXIS_LOW;
    wire [7:0] axis_high = raw_type == TYPE_ATARI5200 ? ATARI5200_AXIS_HIGH : INTELLIVISION_AXIS_HIGH;

    always @* begin
        joystick = 32'd0;
        input_kind = 3'd0;
        if (supported) begin
            // This capability travels WITH the buttons through the mailbox.
            // It is independent of which keys happen to be pressed, so that
            // releasing a key cannot change USB ownership or Numstick policy.
            if (PROFILE == 3) begin
                case (raw_type)
                    TYPE_COLECO: input_kind = 3'd1;
                    TYPE_COLECO_SAC: input_kind = 3'd2;
                    TYPE_INTELLIVISION: input_kind = 3'd3;
                    TYPE_ATARI_KEYPAD: input_kind = 3'd4;
                    TYPE_ATARI7800: input_kind = 3'd5;
                    default: input_kind = 3'd0;
                endcase
            end
            // Jaguar's actual normalized order is R,L,D,U,A,B,C,Option,Pause,
            // followed by 1..9,0,Star,Hash. No arcade Start/Coin interpretation.
            if (analog_type) begin
                // Never combine HAT with axes: the selected controller's
                // documented input source owns all four digital directions.
                joystick[0] = axis_x > axis_high;
                joystick[1] = axis_x < axis_low;
                joystick[2] = axis_y > axis_high;
                joystick[3] = axis_y < axis_low;
            end else if (raw_type != TYPE_ATARI_KEYPAD) case (raw_hat)
                8'd0: joystick[3:0] = 4'b1000;
                8'd1: joystick[3:0] = 4'b1001;
                8'd2: joystick[3:0] = 4'b0001;
                8'd3: joystick[3:0] = 4'b0101;
                8'd4: joystick[3:0] = 4'b0100;
                8'd5: joystick[3:0] = 4'b0110;
                8'd6: joystick[3:0] = 4'b0010;
                8'd7: joystick[3:0] = 4'b1010;
                default: joystick[3:0] = 4'b0000;
            endcase
            case (raw_type)
                TYPE_JAGUAR: begin
                    joystick[4] = raw_buttons[7];
                    joystick[5] = raw_buttons[1];
                    joystick[6] = raw_buttons[0];
                    joystick[7] = raw_buttons[4];
                    joystick[8] = raw_buttons[5];
                end
                TYPE_SNES_NTT: begin
                    // Positional Y/B/A -> Jaguar A/B/C. X/L/R and NTT extras
                    // are deliberately unassigned; no keypad modifiers/chords.
                    joystick[4] = raw_buttons[2];
                    joystick[5] = raw_buttons[0];
                    joystick[6] = raw_buttons[1];
                    joystick[7] = raw_buttons[4];
                    joystick[8] = raw_buttons[5];
                end
                TYPE_COLECO, TYPE_ATARI7800: begin
                    joystick[4] = raw_buttons[0];
                    joystick[5] = raw_buttons[1];
                end
                TYPE_COLECO_SAC: begin
                    joystick[4] = raw_buttons[0];
                    joystick[5] = raw_buttons[1];
                    joystick[6] = raw_buttons[2];
                    joystick[7] = raw_buttons[3];
                end
                TYPE_ATARI5200: begin
                    joystick[4] = raw_buttons[0];
                    joystick[5] = raw_buttons[1];
                    joystick[6] = raw_buttons[2]; // Physical Reset -> Jaguar C only.
                    // Global-table contract. DeviceBuddy labels differ: a
                    // real capture must establish the installed firmware map.
                    joystick[7] = raw_buttons[4];
                    joystick[8] = raw_buttons[5];
                end
                TYPE_INTELLIVISION: begin
                    joystick[4] = raw_buttons[0];
                    joystick[5] = raw_buttons[1];
                    joystick[6] = raw_buttons[2];
                end
                default: ;
            endcase
            // Atari 7800 has only two buttons and directions. Do not reinterpret
            // arbitrary high report bits as a keypad the controller lacks.
            if (raw_type != TYPE_ATARI7800) begin
                joystick[17:9] = raw_buttons[16:8];
                joystick[18] = raw_buttons[18];
                joystick[19] = PROFILE == 2 ? raw_buttons[2] : raw_buttons[17];
                joystick[20] = raw_buttons[19];
            end
        end
    end

`ifndef SYNTHESIS
    initial begin
        if (ATARI5200_AXIS_LOW < 0 || ATARI5200_AXIS_LOW >= ATARI5200_AXIS_HIGH ||
            ATARI5200_AXIS_HIGH > 255 || INTELLIVISION_AXIS_LOW < 0 ||
            INTELLIVISION_AXIS_LOW >= INTELLIVISION_AXIS_HIGH || INTELLIVISION_AXIS_HIGH > 255)
            $fatal(1, "Invalid explicit analogue direction thresholds");
    end
`endif
endmodule
