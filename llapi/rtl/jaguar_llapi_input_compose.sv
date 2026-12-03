// SPDX-License-Identifier: GPL-2.0-or-later
// Consume one already synchronized, coherent LLAPI snapshot. Bits 23:21 carry
// input ownership, never Jaguar button data. Unsupported metadata falls back
// to the complete USB word; no metadata or stale keypad state reaches the core.
module jaguar_llapi_input_compose #(
    parameter integer PROFILE = 0
) (
    input  wire        source_valid,
    input  wire [31:0] snapshot,
    input  wire [31:0] usb_joystick,
    output reg         external_valid,
    output reg         keypad_valid,
    output reg  [31:0] joystick
);
    // The mask identifies controls supplied by LLAPI. Only controls physically
    // absent from a partial controller remain assigned to the same USB player.
    reg [20:0] owned_mask;
    reg kind_supported;
    always @* begin
        owned_mask = 21'h1fffff;
        kind_supported = 1'b1;
        case (snapshot[23:21])
            3'd0: owned_mask = 21'h1fffff; // Jaguar, NTT, Atari 5200
            3'd1: owned_mask = 21'h1ffe3f; // Coleco: USB C, Option, Pause
            3'd2: owned_mask = 21'h1ffeff; // Coleco SAC: USB Pause
            3'd3: owned_mask = 21'h1ffe7f; // Intellivision: USB Option, Pause
            3'd4: owned_mask = 21'h1ffe00; // Atari keypad: USB directions/actions
            3'd5: owned_mask = 21'h00003f; // Atari 7800: directions and A/B only
            default: kind_supported = 1'b0;
        endcase

        joystick = usb_joystick;
        external_valid = 1'b0;
        keypad_valid = 1'b0;
        if (source_valid && (PROFILE == 1 || PROFILE == 2)) begin
            // Legacy profiles retain their complete-word replacement contract.
            joystick = snapshot;
            external_valid = 1'b1;
            keypad_valid = 1'b1;
        end else if (source_valid && PROFILE == 3 && kind_supported) begin
            joystick = {11'd0, (snapshot[20:0] & owned_mask) |
                                (usb_joystick[20:0] & ~owned_mask)};
            external_valid = 1'b1;
            keypad_valid = snapshot[23:21] <= 3'd4;
        end
    end
endmodule

// Keypad capability is distinct from a connected LLAPI controller. A valid
// keypad, including a report with no keys held, suppresses Numstick for the
// selected player 1. Non-keypad controllers keep USB/Numstick keypad support.
// This one enable drives both key generation and its visual overlay.
module jaguar_llapi_numstick_policy #(
    parameter integer PROFILE = 0
) (
    input  wire       requested,
    input  wire       swap_p1p2,
    input  wire [1:0] keypad_valid,
    output wire       enabled
);
    wire player1_keypad_valid = swap_p1p2 ? keypad_valid[1] : keypad_valid[0];
    assign enabled = requested && !(PROFILE == 3 && player1_keypad_valid);
endmodule
