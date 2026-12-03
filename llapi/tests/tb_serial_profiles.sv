// SPDX-License-Identifier: GPL-2.0-or-later
// Real serial LLAPI engines, open-drain peers, profile 3, snapshots and CDC.
// Reports below are documentary synthetic fixtures, never hardware captures.
// In particular, Intellivision keypad/disc simultaneity and the competing
// 5200 mapping documents are physical validation questions, not proven here.
`timescale 1ps/1ps
module tb_serial_profiles #(
    parameter integer DST_HALF_PS = 4701
);
    reg clk_50m = 0, clk_sys = 0, reset = 1, osd = 0;
    always #10000 clk_50m = ~clk_50m;
    always #(DST_HALF_PS) clk_sys = ~clk_sys;

    reg [6:0] remote_out = 7'h7f;
    wire [6:0] user_out;
    wire [6:0] user_in = remote_out & user_out;
    // Poison both USB keypad and upper bits. A valid LLAPI keypad replaces the
    // former; Atari7800 keeps USB keypad ownership. Metadata never reaches games.
    reg [31:0] usb0 = 32'ha01fffff, usb1 = 32'hc01555ff;
    wire [31:0] joy0, joy1;
    wire [1:0] valid, keypad_valid;
    reg swap_p1p2 = 0;
    wire numstick_enabled;
    integer reports = 0, checks = 0, atomic_checks = 0;

    jaguar_llapi_bridge #(.PROFILE(3)) dut (
        .clk_50m(clk_50m), .clk_sys(clk_sys), .reset_async(reset),
        .osd_active(osd), .vblank(1'b0), .user_in(user_in), .user_out(user_out),
        .usb_joy0(usb0), .usb_joy1(usb1), .joy0(joy0), .joy1(joy1),
        .external_valid(valid), .external_keypad_valid(keypad_valid)
    );
    jaguar_llapi_numstick_policy #(.PROFILE(3)) numstick_policy (
        .requested(1'b1), .swap_p1p2(swap_p1p2), .keypad_valid(keypad_valid),
        .enabled(numstick_enabled)
    );

    localparam [31:0] RIGHT=32'h1, LEFT=32'h2, DOWN=32'h4, UP=32'h8,
        A=32'h10, B=32'h20, C=32'h40, OPTION=32'h80, PAUSE=32'h100,
        KEY1=32'h200, KEY2=32'h400, KEY3=32'h800, KEY9=32'h20000,
        ZERO=32'h40000, STAR=32'h80000, HASH=32'h100000;

    // This oracle enumerates the permitted USB fields, independently of the
    // RTL ownership-mask implementation. Golden Jaguar words are supplied by
    // each scenario from named actions, never decoded from DUT signals.
    function automatic [31:0] composed(input [2:0] kind,
                                       input [31:0] golden,
                                       input [31:0] usb_word);
        case (kind)
            0: composed = {11'd0, golden[20:0]};
            1: composed = {11'd0, golden[20:9], usb_word[8:6], golden[5:0]};
            2: composed = {11'd0, golden[20:9], usb_word[8], golden[7:0]};
            3: composed = {11'd0, golden[20:9], usb_word[8:7], golden[6:0]};
            4: composed = {11'd0, golden[20:9], usb_word[8:0]};
            5: composed = {11'd0, usb_word[20:6], golden[5:0]};
            default: composed = 32'hxxxxxxxx;
        endcase
    endfunction

    // During a complete serial report and its CDC handoff, the only legal
    // visible samples are the preceding snapshot and the new complete one.
    // Keeping type metadata and data in the same oracle detects a raw-type
    // driven mask being applied to the preceding controller's button word.
    reg monitor_enabled = 0;
    reg old_valid [0:1], pending [0:1], pending_valid [0:1];
    reg publishable [0:1], allow_loss [0:1];
    reg [2:0] old_kind [0:1], next_kind [0:1];
    reg [31:0] old_word [0:1], next_word [0:1];

    task automatic clear_oracle;
        for (integer p = 0; p < 2; p = p + 1) begin
            old_valid[p] = 0; pending[p] = 0; pending_valid[p] = 0;
            publishable[p] = 0; allow_loss[p] = 0;
            old_kind[p] = 0; next_kind[p] = 0;
            old_word[p] = 0; next_word[p] = 0;
        end
    endtask

    reg [31:0] observed_joy, observed_usb, observed_mailbox;
    reg matches_old, matches_new;
    always @(negedge clk_sys) begin
        #1;
        if (monitor_enabled && !reset && !osd) begin
            for (integer p = 0; p < 2; p = p + 1) begin
                observed_joy = p == 0 ? joy0 : joy1;
                observed_usb = p == 0 ? usb0 : usb1;
                observed_mailbox = dut.received_joystick[p];
                if (valid[p] === 1'b1) begin
                    matches_old = old_valid[p] &&
                        observed_mailbox[23:21] === old_kind[p] &&
                        observed_mailbox[20:0] === old_word[p][20:0] &&
                        keypad_valid[p] === (old_kind[p] != 5) &&
                        observed_joy === composed(old_kind[p], old_word[p], observed_usb);
                    matches_new = pending[p] && pending_valid[p] && publishable[p] &&
                        observed_mailbox[23:21] === next_kind[p] &&
                        observed_mailbox[20:0] === next_word[p][20:0] &&
                        keypad_valid[p] === (next_kind[p] != 5) &&
                        observed_joy === composed(next_kind[p], next_word[p], observed_usb);
                    if (!(matches_old || matches_new))
                        $fatal(1, "port %0d non-atomic kind/data/composition: mailbox=%h joy=%h old=%h/%0d new=%h/%0d publishable=%b",
                            p, observed_mailbox, observed_joy, old_word[p], old_kind[p],
                            next_word[p], next_kind[p], publishable[p]);
                    if (observed_joy[31:21] !== 0 || observed_mailbox[31:24] !== 0)
                        $fatal(1, "port %0d metadata or upper bits reached game inputs", p);
                end else if (valid[p] === 1'b0) begin
                    if (keypad_valid[p] !== 0)
                        $fatal(1, "port %0d invalid input retained keypad priority", p);
                    if (observed_joy !== observed_usb)
                        $fatal(1, "port %0d invalid input did not restore the complete USB word", p);
                    if (old_valid[p] && !allow_loss[p] &&
                        !(pending[p] && !pending_valid[p] && publishable[p]))
                        $fatal(1, "port %0d lost a valid snapshot during a supported transition", p);
                end else $fatal(1, "port %0d external validity is unknown", p);
                atomic_checks = atomic_checks + 1;
            end
        end
    end

    task automatic ticks(input integer n);
        repeat (n) @(negedge clk_50m);
    endtask

    // Wire timings match the accepted protocol fixture in tb_serial_bridge.
    // Neither task forces internal DUT registers or bypasses the serial engine.
    task automatic expect_opcode(input integer port_id, input [7:0] wanted);
        reg [7:0] decoded;
        integer latch_pin, data_pin;
        begin
            latch_pin = port_id == 0 ? 0 : 4;
            data_pin = port_id == 0 ? 1 : 5;
            @(negedge user_out[latch_pin]);
            ticks(251);
            for (integer i = 0; i < 8; i = i + 1) begin
                decoded[i] = ~user_out[data_pin];
                if (i < 7) ticks(224);
            end
            if (decoded !== wanted)
                $fatal(1, "port %0d expected opcode %h, got %h", port_id, wanted, decoded);
            @(posedge user_out[latch_pin]);
            checks = checks + 1;
        end
    endtask

    task automatic remote_reply(input integer port_id, input [103:0] payload);
        integer latch_pin, data_pin;
        begin
            latch_pin = port_id == 0 ? 0 : 4;
            data_pin = port_id == 0 ? 1 : 5;
            ticks(600);
            remote_out[latch_pin] = 0;
            remote_out[data_pin] = 1;
            ticks(100);
            for (integer n = 0; n < 13; n = n + 1) begin
                for (integer i = 0; i < 8; i = i + 1) begin
                    remote_out[data_pin] = 1; ticks(109);
                    remote_out[data_pin] = ~payload[n*8+i]; ticks(115);
                end
                remote_out[data_pin] = 1; ticks(49);
                remote_out[data_pin] = 0; ticks(50);
            end
            remote_out[latch_pin] = 1;
            remote_out[data_pin] = 1;
        end
    endtask

    task automatic expect_port(input integer port_id, input bit wanted_valid,
                               input [2:0] wanted_kind, input [31:0] wanted_word);
        reg [31:0] usb_word, actual, expected;
        begin
            usb_word = port_id == 0 ? usb0 : usb1;
            actual = port_id == 0 ? joy0 : joy1;
            expected = wanted_valid ? composed(wanted_kind, wanted_word, usb_word) : usb_word;
            if (valid[port_id] !== wanted_valid || actual !== expected ||
                keypad_valid[port_id] !== (wanted_valid && wanted_kind != 5))
                $fatal(1, "port %0d valid=%b/%b joy=%h/%h kind=%0d",
                    port_id, valid[port_id], wanted_valid, actual, expected, wanted_kind);
            if (wanted_valid && (dut.received_joystick[port_id][23:21] !== wanted_kind ||
                dut.received_joystick[port_id][20:0] !== wanted_word[20:0]))
                $fatal(1, "port %0d received the wrong coherent mailbox metadata", port_id);
            checks = checks + 1;
        end
    endtask

    task automatic poll_status(input integer port_id, input [7:0] type_id,
                               input [23:0] button_bits, input [7:0] axis_x,
                               input [7:0] axis_y, input [7:0] hat,
                               input bit wanted_valid, input [2:0] wanted_kind,
                               input [31:0] wanted_word);
        reg [103:0] payload;
        integer latch_pin, data_pin;
        begin
            pending[port_id] = 1;
            pending_valid[port_id] = wanted_valid;
            publishable[port_id] = 0;
            next_kind[port_id] = wanted_kind;
            next_word[port_id] = wanted_word;
            latch_pin = port_id == 0 ? 0 : 4;
            data_pin = port_id == 0 ? 1 : 5;
            payload = 104'd0;
            payload[7:0] = type_id;
            payload[31:8] = button_bits;
            payload[39:32] = axis_x;
            payload[47:40] = axis_y;
            payload[55:48] = 8'd128;
            payload[63:56] = 8'd128;
            payload[71:64] = 8'd128;
            payload[79:72] = 8'd128;
            payload[103:96] = hat;
            expect_opcode(port_id, 8'h00);
            ticks(152);
            remote_out[latch_pin] = 0;
            remote_out[data_pin] = 0;
            ticks(200);
            remote_out[latch_pin] = 1;
            remote_out[data_pin] = 1;
            expect_opcode(port_id, 8'h01);
            remote_reply(port_id, payload);
            @(posedge dut.raw_update[port_id]);
            publishable[port_id] = 1;
            @(negedge clk_50m);
            if (!dut.raw_valid[port_id] || dut.raw_type[port_id] !== type_id ||
                dut.raw_buttons[port_id][23:0] !== button_bits ||
                dut.raw_analog[port_id] !== payload[103:32])
                $fatal(1, "port %0d did not publish the exact 13-byte fixture", port_id);
            reports = reports + 1;
            repeat (30) @(negedge clk_sys);
            #2;
            expect_port(port_id, wanted_valid, wanted_kind, wanted_word);
            old_valid[port_id] = wanted_valid;
            old_kind[port_id] = wanted_kind;
            old_word[port_id] = wanted_word;
            pending[port_id] = 0;
            publishable[port_id] = 0;
        end
    endtask

    initial begin
        clear_oracle();
        ticks(10);
        if (user_out !== 7'h7f || valid !== 0 || joy0 !== usb0 || joy1 !== usb1)
            $fatal(1, "reset did not release USER_IO and select USB");
        reset = 0;
        monitor_enabled = 1;

        // Different profiles on both ports: NTT is complete; Coleco borrows
        // only C/Option/Pause. Poisoned USB keypad bits must disappear on both.
        fork
            poll_status(0, 47, 24'h020105, 0, 255, 3, 1, 0, STAR|KEY1|A|B|DOWN|RIGHT);
            poll_status(1, 1,  24'h080202, 255, 0, 7, 1, 1, HASH|KEY2|B|UP|LEFT);
        join
        fork
            poll_status(0, 47, 0, 128, 128, 8, 1, 0, 0);
            poll_status(1, 1,  0, 128, 128, 8, 1, 1, 0);
        join

        // Type and buttons change in the same report. The monitor rejects
        // applying the new kind's USB fields to the old normalized button word.
        fork
            poll_status(0, 34, 24'h040008, 255, 0, 4, 1, 2, ZERO|OPTION|DOWN);
            poll_status(1, 11, 24'h080082, 0, 255, 1, 1, 0, HASH|A|B|UP|RIGHT);
        join
        fork
            poll_status(0, 1,  24'h000101, 128, 128, 6, 1, 1, KEY1|A|LEFT);
            poll_status(1, 47, 24'h000022, 128, 128, 8, 1, 0, PAUSE|C);
        join

        // Experimental axis contract: HAT intentionally disagrees. The 5200
        // Reset button is C, and Intellivision uses its three action controls.
        fork
            poll_status(0, 6,  24'h040035, 201, 49, 4, 1, 0, ZERO|A|C|OPTION|PAUSE|UP|RIGHT);
            poll_status(1, 14, 24'h000004, 49, 201, 0, 1, 3, C|LEFT|DOWN);
        join
        fork
            poll_status(0, 6,  0, 50, 200, 7, 1, 0, 0);
            poll_status(1, 14, 0, 200, 50, 2, 1, 3, 0);
        join
        // Intellivision keypad fixture is centred: this bench does not claim
        // physical keypad+disc operation, which the original hardware limits.
        fork
            poll_status(0, 6,  24'h000200, 128, 128, 8, 1, 0, KEY2);
            poll_status(1, 14, 24'h020000, 128, 128, 8, 1, 3, STAR);
        join

        // Keypad-only device ignores fabricated face buttons/HAT/extreme axes;
        // NTT ignores all extra raw bits 20--23, including the hotkey position.
        fork
            poll_status(0, 43, 24'h0801ff, 0, 255, 0, 1, 4, HASH|KEY1);
            poll_status(1, 47, 24'hf40031, 255, 0, 6, 1, 0, ZERO|B|OPTION|PAUSE|LEFT);
        join
        // A valid keypad keeps USB gameplay live without accepting USB keypad
        // presses. A complete LLAPI controller ignores the changing USB word.
        @(negedge clk_sys);
        usb0 = 32'ha01ffe15;
        usb1 = 32'hf01fff82;
        #2;
        expect_port(0, 1, 4, HASH|KEY1);
        expect_port(1, 1, 0, ZERO|B|OPTION|PAUSE|LEFT);

        // The clipped table row is Atari7800 ID4: two actions and HAT only.
        // Enter and leave kind5 over the real serial path while the other port
        // holds a keypad. Numstick follows keypad capability after player swap,
        // not mere LLAPI connection; fake raw keypad bits have no effect.
        fork
            poll_status(0, 4, 24'hffffff, 0, 255, 1, 1, 5, A|B|UP|RIGHT);
            poll_status(1, 43, 24'h040000, 128, 128, 8, 1, 4, ZERO);
        join
        #2;
        if (!numstick_enabled || valid !== 2'b11 || keypad_valid !== 2'b10)
            $fatal(1, "Atari7800 P1 incorrectly suppressed Numstick or disconnected");
        swap_p1p2 = 1; #2;
        if (numstick_enabled) $fatal(1, "P2 keypad did not take priority after swap");
        fork
            poll_status(0, 43, 0, 128, 128, 8, 1, 4, 0);
            poll_status(1, 4, 24'hfffffc, 255, 0, 8, 1, 5, 0);
        join
        #2;
        if (!numstick_enabled || valid !== 2'b11 || keypad_valid !== 2'b01)
            $fatal(1, "Atari7800 P2 incorrectly suppressed Numstick or decoded extra bits");
        swap_p1p2 = 0; #2;
        if (numstick_enabled) $fatal(1, "released P1 keypad lost Numstick priority");
        fork
            poll_status(0, 4, 0, 128, 128, 8, 1, 5, 0);
            poll_status(1, 77, 24'hffffff, 0, 255, 0, 0, 0, 0);
        join
        #2;
        if (!numstick_enabled || keypad_valid !== 0)
            $fatal(1, "non-keypad/unsupported devices retained keypad priority");

        // Reverse full/keypad-only roles and exercise physical P2's keypad.
        fork
            poll_status(0, 11, 24'h020004, 128, 128, 8, 1, 0, STAR);
            poll_status(1, 43, 24'h0407ff, 255, 0, 1, 1, 4, ZERO|KEY1|KEY2|KEY3);
        join
        fork
            poll_status(0, 27, 24'hffffff, 0, 255, 0, 0, 0, 0);
            poll_status(1, 43, 24'h0407ff, 255, 0, 1, 1, 4, ZERO|KEY1|KEY2|KEY3);
        join
        fork
            poll_status(0, 71, 24'hffffff, 255, 0, 7, 0, 0, 0);
            poll_status(1, 43, 0, 128, 128, 8, 1, 4, 0);
        join
        fork
            poll_status(0, 47, 24'h010002, 128, 128, 2, 1, 0, KEY9|C|RIGHT);
            poll_status(1, 11, 0, 128, 128, 8, 1, 0, 0);
        join

        // P1 stops acknowledging while a different P2 profile continues to
        // exchange real reports. The timeout must release P1's held input only.
        allow_loss[0] = 1;
        fork
            begin
                expect_opcode(0, 8'h00);
                @(posedge dut.raw_fault[0]);
                #1;
                if (dut.raw_valid[0]) $fatal(1, "disconnected P1 retained raw validity");
                repeat (30) @(negedge clk_sys);
                #2;
                expect_port(0, 0, 0, 0);
                old_valid[0] = 0;
                old_word[0] = 0;
                old_kind[0] = 0;
                allow_loss[0] = 0;
            end
            begin
                repeat (14) poll_status(1, 47, 24'h000001, 128, 128, 8, 1, 0, B);
            end
        join
        expect_port(0, 0, 0, 0);
        expect_port(1, 1, 0, B);

        // Even a sub-clock OSD pulse must destroy old data+kind epochs. A new
        // serial report, rather than a stale CDC sample, must establish validity.
        #1234; osd = 1; #1;
        if (valid !== 0 || joy0 !== usb0 || joy1 !== usb1 || user_out !== 7'h7f)
            $fatal(1, "OSD did not immediately clear validity and release pins");
        clear_oracle();
        #1234; osd = 0;
        ticks(20);
        expect_port(0, 0, 0, 0);
        expect_port(1, 0, 0, 0);
        fork
            poll_status(0, 14, 24'h020000, 128, 128, 8, 1, 3, STAR);
            poll_status(1, 43, 24'h080000, 0, 0, 7, 1, 4, HASH);
        join

        #4321; reset = 1; #1;
        if (valid !== 0 || joy0 !== usb0 || joy1 !== usb1 || user_out !== 7'h7f)
            $fatal(1, "active reset did not clear data and kind together");
        clear_oracle();
        ticks(4); reset = 0;
        ticks(30);
        expect_port(0, 0, 0, 0);
        expect_port(1, 0, 0, 0);
        fork
            poll_status(0, 34, 24'h000004, 128, 128, 8, 1, 2, C);
            poll_status(1, 1, 24'h000002, 128, 128, 8, 1, 1, B);
        join

        $display("RESULT {\"test\":\"serial_profiles\",\"profile\":3,\"destination_half_period_ps\":%0d,\"complete_reports\":%0d,\"checks\":%0d,\"atomic_checks\":%0d,\"status\":\"PASS\"}",
            DST_HALF_PS, reports, checks, atomic_checks);
        $finish;
    end

    initial begin #80000000000; $fatal(1, "serial profile bench timeout"); end
endmodule
