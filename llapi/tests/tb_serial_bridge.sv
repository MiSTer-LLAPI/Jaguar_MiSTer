// Real accepted LLAPI state machines, open-drain wire peers, decoder and CDC.
// The peer's reports are synthetic protocol fixtures, not physical captures.
`timescale 1ps/1ps
module tb_serial_bridge #(
    parameter integer PROFILE = 1,
    parameter integer DST_HALF_PS = 4717
);
    reg clk_50m = 0, clk_sys = 0, reset = 1, osd = 0;
    always #10000 clk_50m = ~clk_50m;
    always #(DST_HALF_PS) clk_sys = ~clk_sys;
    reg [6:0] remote_out = 7'h7f;
    wire [6:0] user_out;
    wire [6:0] user_in = remote_out & user_out;
    reg [31:0] usb0 = 32'h80000001, usb1 = 32'h40000002;
    wire [31:0] joy0, joy1;
    wire [1:0] valid;
    wire [6:0] unknown_user_out;
    wire [31:0] unknown_joy0, unknown_joy1;
    wire [1:0] unknown_valid;
    integer reports = 0, checks = 0;
    jaguar_llapi_bridge #(.PROFILE(PROFILE)) dut (
        .clk_50m(clk_50m), .clk_sys(clk_sys), .reset_async(reset),
        .osd_active(osd), .vblank(1'b0), .user_in(user_in), .user_out(user_out),
        .usb_joy0(usb0), .usb_joy1(usb1), .joy0(joy0), .joy1(joy1), .external_valid(valid));
    generate if (PROFILE == 0) begin : also_check_unknown_profile
        jaguar_llapi_bridge #(.PROFILE(99)) unknown_dut (
            .clk_50m(clk_50m), .clk_sys(clk_sys), .reset_async(reset),
            .osd_active(osd), .vblank(1'b0), .user_in(7'h7f), .user_out(unknown_user_out),
            .usb_joy0(usb0), .usb_joy1(usb1), .joy0(unknown_joy0), .joy1(unknown_joy1),
            .external_valid(unknown_valid));
    end else begin
        assign unknown_user_out = 7'h7f;
        assign unknown_joy0 = usb0;
        assign unknown_joy1 = usb1;
        assign unknown_valid = 2'd0;
    end endgenerate

    task automatic ticks(input integer n);
        repeat (n) @(negedge clk_50m);
    endtask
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
                $fatal(1, "port %0d: expected opcode %h, got %h", port_id, wanted, decoded);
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
    task automatic poll_status(input integer port_id, input [7:0] type_id,
                               input [23:0] button_bits, input [7:0] hat);
        reg [103:0] payload;
        integer latch_pin, data_pin;
        begin
            latch_pin = port_id == 0 ? 0 : 4;
            data_pin = port_id == 0 ? 1 : 5;
            payload = 104'h0800008080808080800000000b;
            payload[7:0] = type_id;
            payload[31:8] = button_bits;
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
            @(negedge clk_50m);
            if (!dut.raw_valid[port_id] || dut.raw_type[port_id] !== type_id ||
                dut.raw_buttons[port_id][23:0] !== button_bits ||
                dut.raw_analog[port_id][71:64] !== hat)
                $fatal(1, "port %0d did not publish the complete serial fixture", port_id);
            reports = reports + 1;
        end
    endtask
    task automatic expect_outputs(input [1:0] expected_valid,
                                  input [31:0] expected0, input [31:0] expected1);
        reg [1:0] wanted_valid;
        reg [31:0] wanted0, wanted1;
        begin
            wanted_valid = PROFILE == 0 ? 2'd0 : expected_valid;
            wanted0 = wanted_valid[0] ? expected0 : usb0;
            wanted1 = wanted_valid[1] ? expected1 : usb1;
            repeat (25) @(negedge clk_sys);
            if (valid !== wanted_valid || joy0 !== wanted0 || joy1 !== wanted1)
                $fatal(1, "bridge valid=%b/%b joy0=%h/%h joy1=%h/%h", valid, wanted_valid,
                    joy0, wanted0, joy1, wanted1);
            checks = checks + 1;
        end
    endtask

    initial begin
        ticks(10);
        if (user_out !== 7'h7f || valid !== 0 || joy0 !== usb0 || joy1 !== usb1)
            $fatal(1, "reset did not release USER_IO and select USB");
        reset = 0;
        if (PROFILE == 0) begin
            // Exceed the real driver's initial 7 ms poll deadline without OSD
            // or reset interruptions. Both disabled and unknown profiles must
            // release all seven pins, including the adapter mode-select pin 2.
            repeat (400010) begin
                ticks(1);
                if (user_out !== 7'h7f || valid !== 0 || joy0 !== usb0 || joy1 !== usb1 ||
                    unknown_user_out !== 7'h7f || unknown_valid !== 0 ||
                    unknown_joy0 !== usb0 || unknown_joy1 !== usb1 ||
                    dut.raw_update !== 0 || dut.raw_valid !== 0)
                    $fatal(1, "disabled/unknown profile polled, changed mode, or lost USB fallback");
                checks = checks + 1;
                if (checks == 100000) begin usb0 = 32'h12345678; usb1 = 32'hfedcba98; end
            end
            #1234; osd = 1; #1;
            if (user_out !== 7'h7f || unknown_user_out !== 7'h7f)
                $fatal(1, "disabled profile drove USER_IO during OSD");
            ticks(4); osd = 0; ticks(10);
            expect_outputs(0, 0, 0);
            #1234; reset = 1; #1;
            if (user_out !== 7'h7f || unknown_user_out !== 7'h7f)
                $fatal(1, "disabled profile drove USER_IO during reset");
            ticks(4); reset = 0; ticks(20);
            expect_outputs(0, 0, 0);
            $display("RESULT {\"test\":\"disabled_bridge\",\"profiles\":[0,99],\"no_poll_cycles\":400010,\"checks\":%0d,\"status\":\"PASS\"}", checks);
            $finish;
        end
        fork
            poll_status(0, 11, 24'h060080, 7);
            poll_status(1, 11, 24'h090002, 3);
        join
        expect_outputs(3, 32'h000c001a, 32'h00120025);
        // P1 unsupported type must not disturb a valid P2 report.
        fork
            poll_status(0, 27, 24'hffffff, 0);
            poll_status(1, 11, 24'h090002, 3);
        join
        expect_outputs(2, 0, 32'h00120025);
        // Reconnect with manual Option/Pause; a released pad stays valid.
        fork
            poll_status(0, 11, 24'h000030, 8);
            poll_status(1, 11, 24'h000000, 8);
        join
        expect_outputs(3, 32'h00000180, 0);

        // Stop responding on P1 while keeping real serial reports flowing on P2.
        fork
            begin
                expect_opcode(0, 8'h00);
                @(posedge dut.raw_fault[0]);
                #1;
                if (dut.raw_valid[0]) $fatal(1, "disconnect left driver snapshot valid");
            end
            begin
                repeat (14) poll_status(1, 11, 24'h000002, 8);
            end
        join
        expect_outputs(2, 0, 32'h20);

        // A sub-clock OSD pulse must clear both mailbox epochs, not merely mask
        // the output until an old valid packet can reappear on menu exit.
        #1234; osd = 1; #1;
        if (valid !== 0 || joy0 !== usb0 || joy1 !== usb1 || user_out !== 7'h7f)
            $fatal(1, "OSD assertion did not immediately clear and release");
        #1234; osd = 0;
        ticks(20);
        expect_outputs(0, 0, 0);
        fork
            poll_status(0, 11, 24'h000001, 255);
            poll_status(1, 11, 24'h000080, 2);
        join
        expect_outputs(3, 32'h40, 32'h11);

        #4321; reset = 1; #1;
        if (valid !== 0 || user_out !== 7'h7f) $fatal(1, "active reset failed");
        ticks(4); reset = 0;
        ticks(30);
        expect_outputs(0, 0, 0);
        $display("RESULT {\"test\":\"serial_bridge\",\"profile\":%0d,\"destination_half_period_ps\":%0d,\"complete_reports\":%0d,\"checks\":%0d,\"status\":\"PASS\"}",
            PROFILE, DST_HALF_PS, reports, checks);
        $finish;
    end
    initial begin #80000000000; $fatal(1, "serial bridge bench timeout"); end
endmodule
