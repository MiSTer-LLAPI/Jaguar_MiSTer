`timescale 1ns/1ps
module tb_port_snapshot;
    reg clk = 0, reset = 1;
    always #10 clk = ~clk;
    reg [1:0] enable = 0, valid = 0, update = 0, fault = 0;
    reg [7:0] controller_type [0:1];
    reg [31:0] buttons [0:1];
    reg [7:0] hat [0:1];
    wire [1:0] snapshot_valid, snapshot_update;
    wire [31:0] joystick [0:1];
    integer checks = 0;
    genvar p;
    generate for (p = 0; p < 2; p = p + 1) begin : ports
        jaguar_llapi_port_snapshot #(.PROFILE(1), .TIMEOUT_CYCLES(12)) dut (
            .clk_50m(clk), .reset(reset), .enable(enable[p]), .status_valid(valid[p]),
            .status_update(update[p]), .link_fault(fault[p]), .raw_type(controller_type[p]),
            .raw_buttons(buttons[p]), .raw_hat(hat[p]), .snapshot_valid(snapshot_valid[p]),
            .snapshot_update(snapshot_update[p]), .snapshot_joystick(joystick[p]));
    end endgenerate
    task step;
        @(posedge clk); #1;
        checks = checks + 1;
    endtask
    task sample(input integer port_id, input [31:0] payload);
        @(negedge clk);
        buttons[port_id] = payload;
        update[port_id] = 1;
        step();
        @(negedge clk); update[port_id] = 0;
    endtask
    initial begin
        for (integer n = 0; n < 2; n = n + 1) begin
            controller_type[n] = 11; buttons[n] = 0; hat[n] = 8;
        end
        step();
        if (snapshot_valid !== 0 || joystick[0] !== 0 || joystick[1] !== 0)
            $fatal(1, "reset did not clear both snapshots");
        @(negedge clk); reset = 0; enable = 3; valid = 3;
        step();
        if (snapshot_valid !== 0) $fatal(1, "level validity accepted before complete report");
        sample(0, 32'h80);
        if (snapshot_valid !== 1 || joystick[0] !== 32'h10)
            $fatal(1, "P1 A was not decoded independently");
        sample(1, 32'h20000);
        if (snapshot_valid !== 3 || joystick[1] !== 32'h80000)
            $fatal(1, "P2 Star was not decoded independently");
        @(negedge clk); fault[0] = 1; update[0] = 1;
        step();
        if (snapshot_valid !== 2 || joystick[0] !== 0 || joystick[1] !== 32'h80000)
            $fatal(1, "fault did not dominate update or affected P2");
        @(negedge clk); fault[0] = 0; update[0] = 0;
        sample(0, 32'h2);
        if (snapshot_valid !== 3 || joystick[0] !== 32'h20) $fatal(1, "reconnect failed");
        @(negedge clk); controller_type[0] = 27; update[0] = 1;
        step();
        if (snapshot_valid[0] || joystick[0] !== 0) $fatal(1, "unsupported type retained valid controls");
        @(negedge clk); controller_type[0] = 11; update[0] = 0;
        sample(0, 32'h40000);
        if (!snapshot_valid[0] || joystick[0] !== 32'h40000) $fatal(1, "zero keypad mapping failed");
        @(negedge clk); enable[0] = 0;
        step();
        if (snapshot_valid[0] || joystick[0] !== 0) $fatal(1, "disable did not clear");
        @(negedge clk); enable[0] = 1;
        sample(0, 32'h1);
        for (integer age = 0; age < 11; age = age + 1) begin
            step();
            if (!snapshot_valid[0]) $fatal(1, "snapshot expired early at %0d", age);
        end
        step();
        if (snapshot_valid[0] || joystick[0] !== 0) $fatal(1, "snapshot did not expire at timeout");
        sample(0, 0);
        if (!snapshot_valid[0] || joystick[0] !== 0) $fatal(1, "release packet must stay valid");
        // Each complete unchanged packet refreshes age; pressed state is irrelevant.
        repeat (5) begin repeat (5) step(); sample(0, 0); end
        if (!snapshot_valid[0]) $fatal(1, "unchanged reports failed to refresh age");
        @(negedge clk); valid[0] = 0;
        step();
        if (snapshot_valid[0]) $fatal(1, "driver invalidity ignored");
        #3; reset = 1; #1;
        if (snapshot_valid !== 0 || joystick[0] !== 0 || joystick[1] !== 0)
            $fatal(1, "asynchronous reset did not clear");
        $display("RESULT {\"test\":\"port_snapshot\",\"checks\":%0d,\"status\":\"PASS\"}", checks);
        $finish;
    end
endmodule
