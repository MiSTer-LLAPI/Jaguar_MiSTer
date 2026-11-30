// SPDX-License-Identifier: GPL-2.0-or-later
// Input composition derived from Jaguar.sv:
// Copyright (C) 2018 Sorgelig; Copyright (C) 2018 Gregory Estrade (Torlus).
// MiSTer port: ElectronAsh / OzOnE. Existing upstream credits are retained.
// Preparatory adapter for MiSTer-devel/Jaguar_MiSTer at 43a761d77751bd1f84ca5e13d67c47838877539b.
// All inputs must be coherent snapshots in the Jaguar clk_sys domain.
// external_* uses the Jaguar joystick layout, NOT raw Bliss-Box bit positions.
// A protocol/profile decoder and coherent CDC must precede this module.
// external_valid must fall on disconnect, timeout, or an unsupported profile.
module jaguar_input_frontend (
    input  wire [31:0] usb_joy0, usb_joy1,
    input  wire [15:0] usb_analog0_l, usb_analog0_r,
    input  wire [15:0] usb_analog1_l, usb_analog1_r,
    input  wire  [8:0] usb_spinner0, usb_spinner1,
    input  wire  [1:0] external_enable, external_valid,
    input  wire [31:0] external_joy0, external_joy1,
    input  wire [15:0] external_analog0_l, external_analog0_r,
    input  wire [15:0] external_analog1_l, external_analog1_r,
    input  wire        swap_p1p2,
    input  wire        keyboard_enable,
    input  wire [20:0] keyboard_joystick,
    input  wire        numstick_enable,
    input  wire [11:0] numstick_keypad,
    input  wire        pause_both,
    output wire [31:0] joy0, joy1,
    output wire [15:0] analog0_l, analog0_r, analog1_l,
    output wire  [8:0] spinner0, spinner1
);
    wire use0 = external_enable[0] && external_valid[0];
    wire use1 = external_enable[1] && external_valid[1];
    wire [31:0] selected0 = use0 ? external_joy0 : usb_joy0;
    wire [31:0] selected1 = use1 ? external_joy1 : usb_joy1;
    wire [15:0] selected0_l = use0 ? external_analog0_l : usb_analog0_l;
    wire [15:0] selected0_r = use0 ? external_analog0_r : usb_analog0_r;
    wire [15:0] selected1_l = use1 ? external_analog1_l : usb_analog1_l;
    wire [15:0] selected1_r = use1 ? external_analog1_r : usb_analog1_r;
    wire [31:0] player0 = swap_p1p2 ? selected1 : selected0;
    wire [31:0] player1 = swap_p1p2 ? selected0 : selected1;
    wire [31:0] player0_keyboard = player0 |
        (keyboard_enable ? {11'b0, keyboard_joystick} : 32'b0);

    // Preserve the original order: source -> swap -> keyboard -> Numstick -> pause.
    // Keypad is bits 20:9 (1..9,0,Star,Hash). A/B/C are 4/5/6; Option/Pause 7/8.
    assign joy0 = {player0_keyboard[31:21],
                   numstick_enable ? numstick_keypad : player0_keyboard[20:9],
                   player0_keyboard[8] | pause_both, player0_keyboard[7:0]};
    assign joy1 = {player1[31:9], player1[8] | pause_both, player1[7:0]};
    assign analog0_l = swap_p1p2 ? selected1_l : selected0_l;
    assign analog0_r = swap_p1p2 ? selected1_r : selected0_r;
    assign analog1_l = swap_p1p2 ? selected0_l : selected1_l;
    // Spinner is still the existing MiSTer input. No raw LLAPI axis is guessed.
    assign spinner0 = swap_p1p2 ? usb_spinner1 : usb_spinner0;
    assign spinner1 = swap_p1p2 ? usb_spinner0 : usb_spinner1;
endmodule
