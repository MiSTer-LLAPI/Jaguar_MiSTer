// SPDX-License-Identifier: GPL-2.0-or-later
// Explicit documentary profiles, not evidence of the installed adapter firmware.
// PROFILE 0: disabled. PROFILE 1: vendor FW3/4-style HID layout, Star HID18.
// PROFILE 2: historical table hypothesis, Star HID3. Never alias the two keys.
// PROFILE 3: explicit per-controller mappings, using the common HID9..20 keypad.
// The caller explicitly selects the profile and its HIDn -> payload bit n-1
// contract. Controller type 0x0b is part of that contract, not a universal ID.
module jaguar_llapi_decode #(
    parameter integer PROFILE = 0
) (
    input  wire [7:0]  raw_type,
    input  wire [31:0] raw_buttons,
    input  wire [7:0]  raw_hat,
    input  wire [7:0]  raw_axis_x,
    input  wire [7:0]  raw_axis_y,
    output wire        supported,
    output reg  [31:0] joystick
);
    localparam [7:0] TYPE_COLECO = 8'h01,
                     TYPE_JAGUAR = 8'h0b,
                     TYPE_COLECO_SAC = 8'h22,
                     TYPE_SNES_NTT = 8'h2f;
    wire digital_type = raw_type == TYPE_JAGUAR || raw_type == TYPE_COLECO ||
                        raw_type == TYPE_COLECO_SAC || raw_type == TYPE_SNES_NTT;
    assign supported = ((PROFILE == 1 || PROFILE == 2) && raw_type == TYPE_JAGUAR) ||
                       (PROFILE == 3 && digital_type);

    always @* begin
        joystick = 32'd0;
        if (supported) begin
            // Jaguar's actual normalized order is R,L,D,U,A,B,C,Option,Pause,
            // followed by 1..9,0,Star,Hash. No arcade Start/Coin interpretation.
            case (raw_hat)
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
                TYPE_COLECO: begin
                    joystick[4] = raw_buttons[0];
                    joystick[5] = raw_buttons[1];
                end
                TYPE_COLECO_SAC: begin
                    joystick[4] = raw_buttons[0];
                    joystick[5] = raw_buttons[1];
                    joystick[6] = raw_buttons[2];
                    joystick[7] = raw_buttons[3];
                end
                default: ;
            endcase
            joystick[17:9] = raw_buttons[16:8];
            joystick[18] = raw_buttons[18];
            joystick[19] = PROFILE == 2 ? raw_buttons[2] : raw_buttons[17];
            joystick[20] = raw_buttons[19];
        end
    end
endmodule
