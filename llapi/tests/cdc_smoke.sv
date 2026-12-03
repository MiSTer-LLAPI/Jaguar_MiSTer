// SPDX-License-Identifier: GPL-2.0-or-later
// Small, fitted Quartus fixture for the production CDC report. It deliberately
// instantiates the complete, unchanged bridge: both serial inputs and USB words
// remain dynamic, so the real decoder/composer retain all 50 payload paths.
// This is an API/hierarchy/constraint test, not a Jaguar or board implementation.
module cdc_smoke (
    input  wire        FPGA_CLK2_50,
    input  wire        clk_sys,
    input  wire        reset_async,
    input  wire        osd_active,
    input  wire        vblank,
    input  wire [6:0]  user_in,
    input  wire [31:0] usb_joy0,
    input  wire [31:0] usb_joy1,
    output wire [6:0]  user_out,
    output wire [31:0] joy0,
    output wire [31:0] joy1,
    output wire [1:0]  external_valid,
    output wire [1:0]  external_keypad_valid
);
    jaguar_llapi_bridge #(.PROFILE(3)) llapi_bridge (
        .clk_50m(FPGA_CLK2_50),
        .clk_sys(clk_sys),
        .reset_async(reset_async),
        .osd_active(osd_active),
        .vblank(vblank),
        .user_in(user_in),
        .user_out(user_out),
        .usb_joy0(usb_joy0),
        .usb_joy1(usb_joy1),
        .joy0(joy0),
        .joy1(joy1),
        .external_valid(external_valid),
        .external_keypad_valid(external_keypad_valid)
    );
endmodule
