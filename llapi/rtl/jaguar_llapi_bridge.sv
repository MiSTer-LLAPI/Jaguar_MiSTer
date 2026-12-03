// SPDX-License-Identifier: GPL-2.0-or-later
// Digital Jaguar LLAPI bridge. The enclosing dedicated variant owns USER_IO;
// JagLink and the platform HDMI-audio override must not own these pins as well.
// PROFILE 0/unknown releases every USER pin and never polls either port, keeping
// the adapter in its USB path. Profiles 1/2 are
// explicit documentary contracts; neither proves installed-firmware support.
module jaguar_llapi_bridge #(
    parameter integer PROFILE = 0,
    parameter integer TIMEOUT_CYCLES = 5000000,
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
    input  wire        clk_50m,
    input  wire        clk_sys,
    input  wire        reset_async,
    input  wire        osd_active,
    input  wire        vblank,
    input  wire [6:0]  user_in,
    output reg  [6:0]  user_out,
    input  wire [31:0] usb_joy0,
    input  wire [31:0] usb_joy1,
    output wire [31:0] joy0,
    output wire [31:0] joy1,
    output wire [1:0]  external_valid,
    output wire [1:0]  external_keypad_valid
);
    // Common asynchronous assertion prevents mismatched handshake epochs.
    // Each domain releases its own reset after two local clocks.
    // OSD entry starts a fresh handshake epoch in both domains immediately;
    // a brief open/close cannot expose an old valid snapshot on return.
    wire reset_request = reset_async || osd_active;
    (* async_reg = "true" *) reg [1:0] reset50_pipe = 2'b11;
    (* async_reg = "true" *) reg [1:0] reset_sys_pipe = 2'b11;
    wire reset50 = reset50_pipe[1];
    wire reset_sys = reset_sys_pipe[1];
    always @(posedge clk_50m or posedge reset_request)
        if (reset_request) reset50_pipe <= 2'b11;
        else reset50_pipe <= {reset50_pipe[0], 1'b0};
    always @(posedge clk_sys or posedge reset_request)
        if (reset_request) reset_sys_pipe <= 2'b11;
        else reset_sys_pipe <= {reset_sys_pipe[0], 1'b0};

    (* async_reg = "true" *) reg osd50_meta, osd50_sync;
    (* async_reg = "true" *) reg osd_sys_meta, osd_sys_sync;
    (* async_reg = "true" *) reg vblank_meta, vblank_sync;
    always @(posedge clk_50m or posedge reset50) begin
        if (reset50) begin
            osd50_meta <= 1'b1;
            osd50_sync <= 1'b1;
            vblank_meta <= 1'b0;
            vblank_sync <= 1'b0;
        end else begin
            osd50_meta <= osd_active;
            osd50_sync <= osd50_meta;
            vblank_meta <= vblank;
            vblank_sync <= vblank_meta;
        end
    end
    always @(posedge clk_sys or posedge reset_sys) begin
        if (reset_sys) begin
            osd_sys_meta <= 1'b1;
            osd_sys_sync <= 1'b1;
        end else begin
            osd_sys_meta <= osd_active;
            osd_sys_sync <= osd_sys_meta;
        end
    end

    localparam bit PROFILE_ENABLED = PROFILE == 1 || PROFILE == 2 || PROFILE == 3;
    wire driver_enable = PROFILE_ENABLED && !reset50 && !osd50_sync;
    wire [1:0] latch_out, data_out, raw_valid, raw_update, raw_fault;
    wire [7:0] raw_type [0:1];
    wire [31:0] raw_buttons [0:1];
    wire [71:0] raw_analog [0:1];
    wire [1:0] snapshot_valid, snapshot_update, received_valid;
    wire [31:0] snapshot_joystick [0:1];
    wire [31:0] received_joystick [0:1];

    genvar port_index;
    generate for (port_index = 0; port_index < 2; port_index = port_index + 1) begin : port
        localparam integer LATCH_PIN = port_index == 0 ? 0 : 4;
        localparam integer DATA_PIN = port_index == 0 ? 1 : 5;
        LLAPI_Enhanced #(
            .AUTO_MODES(0), .COMMAND_INTERFACE(0), .ALLOW_MODE_WRITES(0),
            .RAW_COMMANDS(0), .IMMEDIATE_REPOLL(1),
            .EXTENDED_POLL_ACK(port_index == 0)
        ) protocol (
            .CLK_50M(clk_50m), .REPOLL_OFF(1'b0), .ENABLE(driver_enable),
            .IO_LATCH_IN(user_in[LATCH_PIN]), .IO_LATCH_OUT(latch_out[port_index]),
            .IO_DATA_IN(user_in[DATA_PIN]), .IO_DATA_OUT(data_out[port_index]),
            .LLAPI_SYNC(vblank_sync), .LLAPI_EN(),
            .LLAPI_TYPE(raw_type[port_index]), .LLAPI_MODES(),
            .LLAPI_BUTTONS(raw_buttons[port_index]), .LLAPI_ANALOG(raw_analog[port_index]),
            .CMD_VALID(1'b0), .CMD_OPCODE(8'd0), .CMD_PAYLOAD(16'd0),
            .CMD_RAW(1'b0), .CMD_TX_LENGTH(5'd0), .CMD_RX_LENGTH(4'd0), .CMD_TX_DATA(192'd0),
            .CMD_READY(), .CMD_DONE(), .CMD_ERROR(), .CMD_REPLY(), .CMD_REPLY_LENGTH(),
            .MODES_VALID(), .STATUS_VALID(raw_valid[port_index]),
            .STATUS_UPDATE(raw_update[port_index]), .LINK_FAULT(raw_fault[port_index]),
            .FAULT_REASON(), .TYPE_CHANGED(), .LAST_FAULT_REASON(), .poll_timing_us()
        );
        jaguar_llapi_port_snapshot #(
            .PROFILE(PROFILE), .TIMEOUT_CYCLES(TIMEOUT_CYCLES),
            .ATARI5200_AXIS_LOW(ATARI5200_AXIS_LOW), .ATARI5200_AXIS_HIGH(ATARI5200_AXIS_HIGH),
            .ATARI5200_SWAP_XY(ATARI5200_SWAP_XY), .ATARI5200_INVERT_X(ATARI5200_INVERT_X),
            .ATARI5200_INVERT_Y(ATARI5200_INVERT_Y),
            .INTELLIVISION_AXIS_LOW(INTELLIVISION_AXIS_LOW), .INTELLIVISION_AXIS_HIGH(INTELLIVISION_AXIS_HIGH),
            .INTELLIVISION_SWAP_XY(INTELLIVISION_SWAP_XY), .INTELLIVISION_INVERT_X(INTELLIVISION_INVERT_X),
            .INTELLIVISION_INVERT_Y(INTELLIVISION_INVERT_Y)
        ) snapshot (
            .clk_50m(clk_50m), .reset(reset50), .enable(driver_enable),
            .status_valid(raw_valid[port_index]), .status_update(raw_update[port_index]),
            .link_fault(raw_fault[port_index]), .raw_type(raw_type[port_index]),
            .raw_buttons(raw_buttons[port_index]), .raw_hat(raw_analog[port_index][71:64]),
            .raw_axis_x(raw_analog[port_index][7:0]), .raw_axis_y(raw_analog[port_index][15:8]),
            .snapshot_valid(snapshot_valid[port_index]), .snapshot_update(snapshot_update[port_index]),
            .snapshot_joystick(snapshot_joystick[port_index])
        );
        jaguar_llapi_snapshot_cdc transfer (
            .src_clk(clk_50m), .src_reset(reset50),
            .src_valid(snapshot_valid[port_index]), .src_update(snapshot_update[port_index]),
            .src_joystick(snapshot_joystick[port_index]),
            .dst_clk(clk_sys), .dst_reset(reset_sys), .dst_valid(received_valid[port_index]),
            .dst_update(), .dst_joystick(received_joystick[port_index])
        );
    end endgenerate

    wire [1:0] active_snapshot = (reset_sys || osd_sys_sync) ? 2'b00 : received_valid;
    // Decode ownership only after the complete bundle crosses to clk_sys.
    // The same domain already owns the USB words. Invalid metadata releases
    // LLAPI for that player. Keypad capability independently controls Numstick;
    // a connected Atari 7800 remains valid without claiming a numeric keypad.
    jaguar_llapi_input_compose #(.PROFILE(PROFILE)) compose0 (
        .source_valid(active_snapshot[0]), .snapshot(received_joystick[0]),
        .usb_joystick(usb_joy0), .external_valid(external_valid[0]),
        .keypad_valid(external_keypad_valid[0]), .joystick(joy0)
    );
    jaguar_llapi_input_compose #(.PROFILE(PROFILE)) compose1 (
        .source_valid(active_snapshot[1]), .snapshot(received_joystick[1]),
        .usb_joystick(usb_joy1), .external_valid(external_valid[1]),
        .keypad_valid(external_keypad_valid[1]), .joystick(joy1)
    );

    always @* begin
        user_out = 7'h7f;
        if (!reset50 && PROFILE_ENABLED) begin
            user_out[0] = driver_enable ? latch_out[0] : 1'b1;
            user_out[1] = driver_enable ? data_out[0] : 1'b1;
            user_out[2] = osd50_sync;
            user_out[4] = driver_enable ? latch_out[1] : 1'b1;
            user_out[5] = driver_enable ? data_out[1] : 1'b1;
        end
    end
endmodule
